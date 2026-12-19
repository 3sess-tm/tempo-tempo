import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_services.dart';
import 'app_state.dart';
import 'browser_navigation_stub.dart'
    if (dart.library.js_interop) 'browser_navigation_web.dart'
    as browser;
import 'game_data.dart';
import 'verb_builder.dart';
import 'wheel_widget.dart';

void main() {
  runApp(const TempoApp());
}

class TempoApp extends StatefulWidget {
  const TempoApp({super.key});

  @override
  State<TempoApp> createState() => _TempoAppState();
}

class _TempoAppState extends State<TempoApp> with WidgetsBindingObserver {
  late final AppState _state = AppState(
    leaderboard: LeaderboardClient(),
    city: CityClient(),
  );
  StreamSubscription<String>? _routeSubscription;
  StreamSubscription<bool>? _visibilitySubscription;
  Timer? _taxTimer;
  bool _isVisible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _routeSubscription = browser.routeChanges.listen((route) {
      if (route.isNotEmpty) _state.updateTab(route);
    });
    final initialRoute = browser.currentRoute();
    if (initialRoute.isNotEmpty) _state.updateTab(initialRoute);
    _isVisible = browser.isDocumentVisible;
    _visibilitySubscription = browser.visibilityChanges.listen((visible) {
      _isVisible = visible;
      _state.tickCity(visible);
    });
    _taxTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _state.tickCity(_isVisible && browser.isDocumentVisible),
    );
    unawaited(_state.initialize());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isVisible = state == AppLifecycleState.resumed;
    _state.tickCity(_isVisible && browser.isDocumentVisible);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _routeSubscription?.cancel();
    _visibilitySubscription?.cancel();
    _taxTimer?.cancel();
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _state,
    builder: (context, _) => MaterialApp(
      title: 'tempo, tempo – fit in Formen',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: ThemeMode.system,
      home: !_state.initialized
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : _state.loadError != null
          ? Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_state.loadError!),
                ),
              ),
            )
          : TempoHome(state: _state),
    ),
  );

  ThemeData _theme(Brightness brightness) {
    final palette = _state.catalog == null
        ? const {
            'inner': '#9E3F2E',
            'presentInk': '#3D5A35',
            'perfectInk': '#7D3426',
          }
        : _state.activePalette;
    Color color(String key, Color fallback) {
      final value = palette[key];
      if (value == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) {
        return fallback;
      }
      return Color(int.parse(value.substring(1), radix: 16) | 0xFF000000);
    }

    Color vivid(String key, double lightness) {
      final source = color(key, const Color(0xFF9E3F2E));
      return HSLColor.fromColor(
        source,
      ).withSaturation(.84).withLightness(lightness).toColor();
    }

    final primary = vivid('inner', brightness == Brightness.light ? .39 : .7);
    final secondary = vivid(
      'presentInk',
      brightness == Brightness.light ? .4 : .72,
    );
    final tertiary = vivid(
      'perfectInk',
      brightness == Brightness.light ? .43 : .74,
    );
    final hue = HSLColor.fromColor(primary);
    final background = hue
        .withSaturation(.32)
        .withLightness(brightness == Brightness.light ? .96 : .11)
        .toColor();
    final surface = hue
        .withSaturation(.22)
        .withLightness(brightness == Brightness.light ? .99 : .17)
        .toColor();
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: brightness,
      surface: surface,
    ).copyWith(
      primary: primary,
      secondary: secondary,
      tertiary: tertiary,
      surface: surface,
    );
    final fontFamily = switch (_state.activeSkinId) {
      'pergament' || 'bronze' || 'lavendel' => 'serif',
      'mitternacht' || 'waldbeere' || 'schiefer' || 'aureum' => 'monospace',
      _ => null,
    };
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.primary,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 1,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: .4),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 46),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      visualDensity: VisualDensity.adaptivePlatformDensity,
    );
  }
}

class TempoHome extends StatefulWidget {
  const TempoHome({required this.state, super.key});

  final AppState state;

  @override
  State<TempoHome> createState() => _TempoHomeState();
}

class _TempoHomeState extends State<TempoHome> {
  bool _wheelCollapsed = false;
  bool _introScheduled = false;

  static const _routes = [
    ('practice', 'Üben', Icons.edit_note),
    ('identify', 'Bestimmen', Icons.manage_search),
    ('my-verbs', 'Meine Verben', Icons.add_circle_outline),
    ('shop', 'Shop', Icons.storefront),
    ('rome', 'Städte', Icons.map_outlined),
    ('downloads', 'Downloads', Icons.download_outlined),
    ('leaderboard', 'Rangliste', Icons.leaderboard),
    ('help', 'Hilfe', Icons.help_outline),
  ];

  @override
  void initState() {
    super.initState();
    if (!widget.state.introSeen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_introScheduled) {
          _introScheduled = true;
          _showIntroductionAgain(markSeen: true);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Scaffold(
      drawer: _navigationDrawer(),
      appBar: AppBar(
        leading: Builder(
          builder: (context) => IconButton(
            tooltip: 'Navigation öffnen',
            onPressed: Scaffold.of(context).openDrawer,
            icon: const Icon(Icons.menu),
          ),
        ),
        title: const Text(
          'tempo, tempo',
          style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1),
        ),
        actions: [
          if (compact)
            PopupMenuButton<String>(
              tooltip: 'Menü',
              onSelected: (action) async {
                if (action == 'sound') {
                  state.setSound(!state.soundEnabled);
                } else if (action == 'intro') {
                  await _showIntroductionAgain();
                } else if (action == 'fullscreen') {
                  await browser.toggleFullscreen();
                } else {
                  browser.printPage();
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'sound', child: Text('Ton umschalten')),
                PopupMenuItem(value: 'intro', child: Text('Einführung')),
                PopupMenuItem(value: 'fullscreen', child: Text('Vollbild')),
                PopupMenuItem(value: 'print', child: Text('Drucken')),
              ],
            )
          else ...[
            IconButton(
              tooltip: state.soundEnabled
                  ? 'Ton ausschalten'
                  : 'Ton einschalten',
              onPressed: () => state.setSound(!state.soundEnabled),
              icon: Icon(
                state.soundEnabled ? Icons.volume_up : Icons.volume_off,
              ),
            ),
            IconButton(
              tooltip: 'Einführung anzeigen',
              onPressed: _showIntroductionAgain,
              icon: const Icon(Icons.menu_book_outlined),
            ),
            IconButton(
              tooltip: 'Vollbild umschalten',
              onPressed: () async {
                await browser.toggleFullscreen();
              },
              icon: const Icon(Icons.fullscreen),
            ),
            IconButton(
              tooltip: 'Drucken',
              onPressed: browser.printPage,
              icon: const Icon(Icons.print_outlined),
            ),
          ],
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1500),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 1050;
                final wheel = _wheelSection();
                final content = _contentSection();
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  child: Column(
                    children: [
                      wide
                          ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(width: 480, child: wheel),
                              const SizedBox(width: 18),
                              Expanded(child: content),
                            ],
                          )
                          : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [wheel, content],
                          ),
                      _footer(),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _wheelSection() {
    final state = widget.state;
    final size = MediaQuery.sizeOf(context).width.clamp(280, 480).toDouble();
    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                if (_wheelCollapsed)
                  Row(
                    children: [
                      Icon(
                        Icons.toys_outlined,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(child: Text('Drehscheibe eingeklappt')),
                      FilledButton.tonalIcon(
                        onPressed: () => setState(() {
                          _wheelCollapsed = false;
                        }),
                        icon: const Icon(Icons.expand_more),
                        label: const Text('Anzeigen'),
                      ),
                    ],
                  )
                else ...[
                  if (state.activeTab == 'practice' ||
                      state.activeTab == 'identify')
                    _PracticeWheelPrompt(state: state),
                  const SizedBox(height: 8),
                  AnimatedBuilder(
                    animation: state.wheelChanges,
                    builder: (context, _) => Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          state.itemLabel,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          '· ${state.data.tenses[state.selectedTense]}',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: size),
                    child: WheelWidget(
                      key: const ValueKey('wheel-widget'),
                      state: state,
                    ),
                  ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      FilterChip(
                        selected: state.snapEnabled,
                        label: const Text('Einrasten'),
                        onSelected: (value) => setState(() {
                          state.snapEnabled = value;
                        }),
                      ),
                      TextButton.icon(
                        onPressed: () => setState(() {
                          _wheelCollapsed = true;
                        }),
                        icon: const Icon(Icons.expand_less),
                        label: const Text('Scheibe einklappen'),
                      ),
                    ],
                  ),
                  Text(
                    'Tippe auf einen Ringabschnitt oder ziehe den Ring. '
                    'Mitte: Wort · außen: Tempus oder Kasus.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (!state.data.isDeclension) const _LatinSyntaxLegend(),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _contentSection() {
    final state = widget.state;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _WalletCard(state: state),
        const SizedBox(height: 12),
        if (state.notice != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(state.notice!),
              trailing: IconButton(
                tooltip: 'Schließen',
                onPressed: () => setState(() => state.notice = null),
                icon: const Icon(Icons.close),
              ),
            ),
          ),
        _activePanel(),
      ],
    );
  }

  Widget _footer() => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Wrap(
      alignment: WrapAlignment.center,
      spacing: 16,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TextButton(
          onPressed: () => unawaited(
            _openFooterLink(
              context,
              Uri.https('tempo-tempo.cozmo-city.com', '/impressum'),
            ),
          ),
          child: const Text('Impressum'),
        ),
        TextButton(
          onPressed: () => unawaited(
            _openFooterLink(
              context,
              Uri(
                scheme: 'mailto',
                path: 'latin@cozmo-city.com',
                queryParameters: {'subject': 'Kontakt zu tempo, tempo'},
              ),
            ),
          ),
          child: const Text('Kontakt'),
        ),
        TextButton(
          onPressed: () => unawaited(
            _openFooterLink(
              context,
              Uri.https('github.com', '/3sess-tm/tempo-tempo'),
            ),
          ),
          child: const Text('GitHub'),
        ),
      ],
    ),
  );

  Future<void> _openFooterLink(BuildContext context, Uri uri) async {
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Der Link konnte nicht geöffnet werden.')),
      );
    }
  }

  Widget _navigationDrawer() {
    final state = widget.state;
    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            const DrawerHeader(
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Text(
                  'tempo, tempo',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  for (final route in _routes)
                    if (route.$1 != 'my-verbs' || !state.isNounMode)
                      Builder(
                        builder: (drawerContext) => ListTile(
                          selected: state.activeTab == route.$1,
                          leading: Icon(route.$3),
                          title: Text(route.$2),
                          onTap: () {
                            Scaffold.of(drawerContext).closeDrawer();
                            if (route.$1 == 'my-verbs') {
                              unawaited(state.activateWheel('my-verbs'));
                            }
                            state.updateTab(route.$1);
                            browser.pushRoute(route.$1);
                          },
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _activePanel() {
    final state = widget.state;
    return switch (state.activeTab) {
      'identify' => _IdentifyPanel(state: state),
      'my-verbs' => _CustomVerbsPanel(state: state),
      'shop' => _ShopPanel(state: state),
      'rome' => _RomePanel(state: state),
      'downloads' => const _DownloadsPanel(),
      'leaderboard' => _LeaderboardPanel(state: state),
      'help' => _HelpPanel(state: state),
      _ => _PracticePanel(state: state),
    };
  }

  Future<void> _showIntroductionAgain({bool markSeen = false}) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Willkommen bei tempo, tempo'),
        content: const Text(
          'Drehe den mittleren Ring für das Wort und den äußeren Ring für '
          'Tempus oder Kasus. Formen lassen sich eintippen oder auf der '
          'Scheibe aufdecken. Im Shop findest du weitere Räder und Skins; '
          'in Rom baust du mit erspielten Assen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Schließen'),
          ),
        ],
      ),
    );
    if (markSeen) await widget.state.markIntroSeen();
  }
}

class _WalletCard extends StatelessWidget {
  const _WalletCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final coins = CoinBreakdown.fromAsses(state.purse);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Münzkasse',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text(
                  '${state.purse} ${state.purse == 1 ? 'As' : 'Asse'}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                _CoinCount(
                  symbol: 'I',
                  color: const Color(0xFFD5A943),
                  count: coins.aurei,
                  label: coins.aurei == 1 ? 'Aureus' : 'Aurei',
                ),
                _CoinCount(
                  symbol: 'XVI',
                  color: const Color(0xFFA8B0B5),
                  count: coins.denarii,
                  label: coins.denarii == 1 ? 'Denar' : 'Denare',
                ),
                _CoinCount(
                  symbol: 'IV',
                  color: const Color(0xFFB87343),
                  count: coins.sestertii,
                  label: coins.sestertii == 1 ? 'Sesterz' : 'Sesterzen',
                ),
                _CoinCount(
                  symbol: 'I',
                  color: const Color(0xFF80614D),
                  count: coins.asses,
                  label: coins.asses == 1 ? 'As' : 'Asse',
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Gesamtwert: ${state.purse} ${state.purse == 1 ? 'As' : 'Asse'} · '
              'verdient: ${state.earned}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: state.purse == 0
                    ? null
                    : () => _confirmEmpty(context),
                child: const Text('Kasse leeren'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmEmpty(BuildContext context) async {
    final empty = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kasse leeren?'),
        content: const Text('Deine verfügbaren Asse werden auf 0 gesetzt.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leeren'),
          ),
        ],
      ),
    );
    if (empty == true) await state.emptyPurse();
  }
}

class _PracticeWheelPrompt extends StatelessWidget {
  const _PracticeWheelPrompt({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final identifying = state.activeTab == 'identify';
    final form = identifying ? state.identificationForm : state.practiceForm;
    if (form == null) return const SizedBox.shrink();
    final data = state.data;
    final detail = data.isDeclension
        ? '${data.tenses[form.tense]} · ${data.persons[form.person]}'
        : data.tenses[form.tense];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            identifying ? 'Bestimme diese Form' : 'Gesucht für diese Runde',
            style: Theme.of(context).textTheme.labelMedium,
          ),
          const SizedBox(height: 2),
          if (identifying)
            LatinFormText(
              form: form,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            )
          else
            Text(
              form.german,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          if (!identifying)
            Text(detail, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _CoinCount extends StatelessWidget {
  const _CoinCount({
    required this.symbol,
    required this.color,
    required this.count,
    required this.label,
  });

  final String symbol;
  final Color color;
  final int count;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [color.withValues(alpha: .5), color],
          ),
          border: Border.all(color: color.withValues(alpha: .8), width: 2),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: .2),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Text(
          symbol,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: symbol.length > 2 ? 8 : 10,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      const SizedBox(width: 7),
      Text('$count $label'),
    ],
  );
}

class _PracticePanel extends StatefulWidget {
  const _PracticePanel({required this.state});

  final AppState state;

  @override
  State<_PracticePanel> createState() => _PracticePanelState();
}

class _PracticePanelState extends State<_PracticePanel> {
  final TextEditingController _answer = TextEditingController();
  late int _lastPracticeRound;

  @override
  void initState() {
    super.initState();
    _lastPracticeRound = widget.state.practiceRound;
    widget.state.addListener(_clearAnswerForNextRound);
  }

  @override
  void didUpdateWidget(covariant _PracticePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) {
      oldWidget.state.removeListener(_clearAnswerForNextRound);
      _lastPracticeRound = widget.state.practiceRound;
      widget.state.addListener(_clearAnswerForNextRound);
    }
  }

  @override
  void dispose() {
    widget.state.removeListener(_clearAnswerForNextRound);
    _answer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final data = state.data;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ModePicker(state: state),
            const SizedBox(height: 12),
            _TenseFilter(state: state),
            const SizedBox(height: 14),
            Text(
              'Deutsch → Latein',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              state.practiceForm == null
                  ? 'Aufgabe wird geladen …'
                  : data.isDeclension
                  ? '${state.practiceForm!.german} — '
                        '${data.tenses[state.practiceForm!.tense]}, '
                        '${data.persons[state.practiceForm!.person]}'
                  : state.practiceForm!.german,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _answer,
              key: ValueKey('practice-answer-${state.practiceRound}'),
              enabled: !state.practiceDone,
              autocorrect: false,
              textCapitalization: TextCapitalization.none,
              decoration: const InputDecoration(
                labelText: 'Lateinische Form',
                hintText: 'z. B. rogābāmus',
              ),
              onChanged: state.setInput,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 6),
            _MacronButtons(onInsert: _insertMacron),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton(
                  onPressed: state.practiceDone
                      ? null
                      : _submit,
                  child: const Text('Prüfen'),
                ),
                OutlinedButton(
                  onPressed: () {
                    state.newPractice();
                  },
                  child: const Text('Nächste Form'),
                ),
                OutlinedButton(
                  onPressed: state.practiceDone
                      ? null
                      : state.showPracticeSolution,
                  child: const Text('Lösung zeigen'),
                ),
              ],
            ),
            if (state.practiceMessage.isNotEmpty) ...[
              const SizedBox(height: 10),
              _MessageBox(text: state.practiceMessage),
            ],
            const SizedBox(height: 10),
            _TrainingStats(state: state),
          ],
        ),
      ),
    );
  }

  void _insertMacron(String value) {
    final selection = _answer.selection;
    final start = selection.isValid ? selection.start : _answer.text.length;
    final end = selection.isValid ? selection.end : start;
    final text = _answer.text.replaceRange(start, end, value);
    _answer.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start + value.length),
    );
    widget.state.setInput(text);
  }

  void _submit() {
    widget.state.submitPractice();
    if (widget.state.practiceDone) _answer.clear();
  }

  void _clearAnswerForNextRound() {
    if (_lastPracticeRound == widget.state.practiceRound) return;
    _lastPracticeRound = widget.state.practiceRound;
    _answer.clear();
  }
}

class _ModePicker extends StatelessWidget {
  const _ModePicker({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      ChoiceChip(
        selected: !state.isNounMode && !state.data.isRelativePronoun,
        label: const Text('Verben'),
        onSelected: (_) {
          if (state.data.isRelativePronoun) {
            unawaited(state.activateWheel('starter'));
          } else {
            state.setMode(false);
          }
        },
      ),
      ChoiceChip(
        selected: state.isNounMode,
        label: const Text('Substantive'),
        onSelected: (_) => state.setMode(true),
      ),
      if (state.data.isRelativePronoun ||
          state.ownedWheels.contains('relative-pronouns'))
        ChoiceChip(
          selected: state.data.isRelativePronoun,
          label: const Text('Relativpronomen'),
          onSelected: (_) =>
              unawaited(state.activateWheel('relative-pronouns')),
        ),
    ],
  );
}

class _LatinSyntaxLegend extends StatelessWidget {
  const _LatinSyntaxLegend();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 2,
      children: [
        _LegendItem(label: 'Stamm', color: colors.onSurface),
        _LegendItem(label: 'Bindevokal', color: colors.tertiary),
        _LegendItem(label: 'Tempuszeichen', color: colors.primary),
        _LegendItem(label: 'Endung', color: colors.error),
        _LegendItem(label: 'Perfektzeichen', color: colors.secondary),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, size: 8, color: color),
      const SizedBox(width: 4),
      Text(label, style: Theme.of(context).textTheme.labelSmall),
    ],
  );
}

class _MacronButtons extends StatelessWidget {
  const _MacronButtons({required this.onInsert});

  final ValueChanged<String> onInsert;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    children: ['ā', 'ē', 'ī', 'ō', 'ū'].map((letter) {
      return TextButton(onPressed: () => onInsert(letter), child: Text(letter));
    }).toList(),
  );
}

class _TenseFilter extends StatelessWidget {
  const _TenseFilter({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 3,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      const Text('Üben:'),
      ...List.generate(state.data.tenses.length, (index) {
        return FilterChip(
          selected: state.selectedTenses.contains(index),
          label: Text(state.data.tenses[index]),
          onSelected: (_) => state.toggleTense(index),
        );
      }),
      if (state.selectedTenses.isEmpty)
        const Text('alle', style: TextStyle(fontSize: 12)),
    ],
  );
}

class _TrainingStats extends StatelessWidget {
  const _TrainingStats({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 14,
        runSpacing: 4,
        children: [
          Text('🔥 Serie ${state.streak} (Rekord ${state.bestStreak})'),
          Text(
            '🎯 Tagesziel ${math.min(state.dailyCount, 10)}/10'
            '${state.dailyGoalReached ? ' ✓' : ''}',
          ),
          Text('${state.correctCount} von ${state.attemptCount} richtig'),
          if (state.weakForms.isNotEmpty)
            Text('🧩 ${state.weakForms.length} Wackelformen'),
        ],
      ),
      const SizedBox(height: 5),
      LinearProgressIndicator(
        value: math.min(state.dailyCount / 10, 1),
        minHeight: 5,
      ),
    ],
  );
}

class _IdentifyPanel extends StatelessWidget {
  const _IdentifyPanel({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final form = state.identificationForm;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ModePicker(state: state),
            const SizedBox(height: 12),
            _TenseFilter(state: state),
            const SizedBox(height: 16),
            Text(
              'Form bestimmen',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            form == null
                ? Text(
                    '–',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  )
                : LatinFormText(
                    form: form,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontFamily: 'serif',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
            const SizedBox(height: 8),
            Text(
              state.data.isRelativePronoun
                  ? 'Stelle Relativpronomen und Kasus ein; wähle Singular oder Plural in der passenden Zeile.'
                  : state.isNounMode
                  ? 'Stelle Substantiv und Kasus ein; wähle Singular oder Plural in der passenden Zeile.'
                  : 'Stelle Verb und Tempus auf der Scheibe ein und prüfe.',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: state.checkIdentification,
                  child: const Text('Prüfen'),
                ),
                OutlinedButton(
                  onPressed: state.newIdentification,
                  child: const Text('Neue Form'),
                ),
                OutlinedButton(
                  onPressed: state.identificationDone
                      ? null
                      : state.showIdentificationSolution,
                  child: const Text('Lösung'),
                ),
              ],
            ),
            if (state.identifyMessage.isNotEmpty) ...[
              const SizedBox(height: 10),
              _MessageBox(text: state.identifyMessage),
            ],
          ],
        ),
      ),
    );
  }
}

class _MessageBox extends StatelessWidget {
  const _MessageBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.secondaryContainer,
      borderRadius: BorderRadius.circular(10),
    ),
    child: SelectableText(text),
  );
}

class _ShopPanel extends StatelessWidget {
  const _ShopPanel({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Shop', style: Theme.of(context).textTheme.titleLarge),
          Text('${state.purse} Asse verfügbar'),
          if (state.shopStatus.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(state.shopStatus),
            ),
          const SizedBox(height: 8),
          Text('Räder', style: Theme.of(context).textTheme.titleMedium),
          ...state.catalog!.wheels.map((wheel) {
            final owned = state.ownedWheels.contains(wheel.id);
            final active = state.activeWheelId == wheel.id;
            return Card(
              child: ListTile(
                title: Text(wheel.name),
                subtitle: Text(
                  '${wheel.description}\n'
                  '${owned ? (active ? 'Ausgerüstet' : 'Im Besitz') : '${wheel.price} Asse · nur auf diesem Gerät'}',
                ),
                isThreeLine: true,
                trailing: FilledButton.tonal(
                  onPressed: active ? null : () => state.buyWheel(wheel.id),
                  child: Text(
                    active
                        ? 'Aktiv'
                        : owned
                        ? 'Ausrüsten'
                        : 'Kaufen',
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 12),
          Text(
            'Appweite Designs',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            'Farbwelt, Kontraste und teilweise Schrift verändern die ganze App.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          ...state.catalog!.skins.map((skin) {
            final owned = state.ownedSkins.contains(skin.id);
            final active = state.activeSkinId == skin.id;
            return Card(
              child: ListTile(
                leading: _SkinSwatch(palette: skin.palette),
                title: Text(skin.name),
                subtitle: Text(
                  '${skin.description} · '
                  '${owned
                      ? (active ? 'Aktiv' : 'Im Besitz')
                      : skin.gloriaPrice > 0
                      ? '${skin.gloriaPrice} Gloria'
                      : '${skin.price} Asse'}',
                ),
                trailing: FilledButton.tonal(
                  onPressed: active ? null : () => state.buySkin(skin.id),
                  child: Text(
                    active
                        ? 'Aktiv'
                        : owned
                        ? 'Aktivieren'
                        : 'Kaufen',
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    ),
  );
}

class _SkinSwatch extends StatelessWidget {
  const _SkinSwatch({required this.palette});

  final Map<String, String> palette;

  @override
  Widget build(BuildContext context) {
    Color shade(String key, Color fallback) {
      final value = palette[key];
      if (value == null) return fallback;
      final source = Color(
        int.parse(value.substring(1), radix: 16) | 0xFF000000,
      );
      return HSLColor.fromColor(source)
          .withSaturation(.82)
          .withLightness(.66)
          .toColor();
    }

    return CircleAvatar(
      backgroundColor: shade('present', Colors.green.shade100),
      child: CircleAvatar(
        radius: 11,
        backgroundColor: shade('perfect', Colors.red.shade100),
      ),
    );
  }
}

class _CustomVerbsPanel extends StatefulWidget {
  const _CustomVerbsPanel({required this.state});

  final AppState state;

  @override
  State<_CustomVerbsPanel> createState() => _CustomVerbsPanelState();
}

class _CustomVerbsPanelState extends State<_CustomVerbsPanel> {
  final _line = TextEditingController();
  final _third = TextEditingController();
  final _past = TextEditingController();
  final _participle = TextEditingController();
  final _code = TextEditingController();
  final _message = ValueNotifier<String>('');
  String _previousMeaning = '';
  String _auxiliary = 'haben';
  CustomVerb? _preview;

  @override
  void dispose() {
    _line.dispose();
    _third.dispose();
    _past.dispose();
    _participle.dispose();
    _code.dispose();
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Meine Verben', style: Theme.of(context).textTheme.titleLarge),
            Text(
              '${state.customVerbs.length} von 8 Verben auf der eigenen Scheibe. '
              'Regelmäßige a-, e-, i- und konsonantische Verben werden erzeugt.',
            ),
            const SizedBox(height: 10),
            for (var index = 0; index < state.customVerbs.length; index++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${state.customVerbs[index].infinitive}, '
                  '${state.customVerbs[index].present}, '
                  '${state.customVerbs[index].perfect}',
                ),
                subtitle: Text(
                  '${state.customVerbs[index].meaning} · '
                  '${_conjugationFor(index, state)}',
                ),
                trailing: IconButton(
                  tooltip: 'Verb entfernen',
                  onPressed: () => state.removeCustomVerb(index),
                  icon: const Icon(Icons.delete_outline),
                ),
              ),
            const Divider(),
            Text('Neues Verb', style: Theme.of(context).textTheme.titleMedium),
            TextField(
              controller: _line,
              decoration: const InputDecoration(
                labelText: 'Stammformen – Bedeutung',
                hintText: 'mittere, mittō, mīsī – schicken',
              ),
              onChanged: (_) => _updatePreview(),
            ),
            const SizedBox(height: 5),
            _MacronButtons(onInsert: _insertMacron),
            Text(
              'Infinitiv, 1. Sg. Präsens, 1. Sg. Perfekt und deutsche Bedeutung. '
              'Längenstriche sind optional.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Deutsche Formen anpassen'),
              children: [
                TextField(
                  controller: _third,
                  decoration: const InputDecoration(labelText: 'er/sie/es …'),
                  onChanged: (_) => _updatePreview(keepOverrides: true),
                ),
                TextField(
                  controller: _past,
                  decoration: const InputDecoration(
                    labelText: 'ich … (Präteritum)',
                  ),
                  onChanged: (_) => _updatePreview(keepOverrides: true),
                ),
                TextField(
                  controller: _participle,
                  decoration: const InputDecoration(labelText: 'Partizip II'),
                  onChanged: (_) => _updatePreview(keepOverrides: true),
                ),
                DropdownButtonFormField<String>(
                  initialValue: _auxiliary,
                  decoration: const InputDecoration(labelText: 'Perfekt mit'),
                  items: const [
                    DropdownMenuItem(value: 'haben', child: Text('haben')),
                    DropdownMenuItem(value: 'sein', child: Text('sein')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      _auxiliary = value;
                      _updatePreview(keepOverrides: true);
                    }
                  },
                ),
              ],
            ),
            if (_preview != null) _previewTable(_preview!),
            ValueListenableBuilder<String>(
              valueListenable: _message,
              builder: (context, message, _) => message.isEmpty
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(message),
                    ),
            ),
            Wrap(
              spacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _addVerb,
                  icon: const Icon(Icons.add),
                  label: const Text('Auf die Scheibe'),
                ),
                OutlinedButton.icon(
                  onPressed: _copyList,
                  icon: const Icon(Icons.copy),
                  label: const Text('Teilen-Code kopieren'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _code,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Teilen-Code laden'),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: _loadList,
                child: const Text('Verbliste laden'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _conjugationFor(int index, AppState state) {
    try {
      return GameData.fromCustomVerbs(state.customVerbs).conjugations[index];
    } on FormatException {
      return '';
    }
  }

  Widget _previewTable(CustomVerb verb) {
    final data = GameData.fromCustomVerbs([verb]);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${verb.infinitive}, ${verb.present}, ${verb.perfect} · '
            '${data.conjugations.first} · ${data.perfectNotes.first}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: [
                const DataColumn(label: Text('Person')),
                ...data.tenses.map((tense) => DataColumn(label: Text(tense))),
              ],
              rows: List.generate(
                6,
                (person) => DataRow(
                  cells: [
                    DataCell(Text(data.persons[person])),
                    ...List.generate(6, (tense) {
                      final form = data.forms.firstWhere(
                        (item) => item.person == person && item.tense == tense,
                      );
                      return DataCell(
                        LatinFormText(
                          form: form,
                          textAlign: TextAlign.start,
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _updatePreview({bool keepOverrides = false}) {
    try {
      final parsed = VerbBuilder.parse(_line.text).entry;
      if (!keepOverrides && parsed.meaning != _previousMeaning) {
        _third.text = parsed.thirdPerson;
        _past.text = parsed.past;
        _participle.text = parsed.participle;
        _auxiliary = parsed.auxiliary;
        _previousMeaning = parsed.meaning;
      }
      final verb = CustomVerb(
        infinitive: parsed.infinitive,
        present: parsed.present,
        perfect: parsed.perfect,
        meaning: parsed.meaning,
        thirdPerson: _third.text.isEmpty ? parsed.thirdPerson : _third.text,
        past: _past.text.isEmpty ? parsed.past : _past.text,
        participle: _participle.text.isEmpty
            ? parsed.participle
            : _participle.text,
        auxiliary: _auxiliary,
        noMacrons: parsed.noMacrons,
      );
      GameData.fromCustomVerbs([verb]);
      setState(() => _preview = verb);
      _message.value = '';
    } on FormatException catch (error) {
      setState(() => _preview = null);
      _message.value = error.message;
    }
  }

  Future<void> _addVerb() async {
    _updatePreview();
    final preview = _preview;
    if (preview == null) return;
    try {
      await widget.state.saveCustomVerb(preview);
      _line.clear();
      _third.clear();
      _past.clear();
      _participle.clear();
      _previousMeaning = '';
      setState(() => _preview = null);
      _message.value = widget.state.customStatus;
    } on FormatException catch (error) {
      _message.value = error.message;
    }
  }

  Future<void> _copyList() async {
    final code = widget.state.exportCustomVerbs();
    await Clipboard.setData(ClipboardData(text: code));
    _message.value = 'Teilen-Code kopiert.';
  }

  Future<void> _loadList() async {
    try {
      await widget.state.importCustomVerbs(_code.text);
      _message.value = widget.state.customStatus;
    } on FormatException catch (error) {
      _message.value = error.message;
    }
  }

  void _insertMacron(String letter) {
    final current = _line.value;
    final start = current.selection.isValid
        ? current.selection.start
        : current.text.length;
    final end = current.selection.isValid ? current.selection.end : start;
    _line.value = TextEditingValue(
      text: current.text.replaceRange(start, end, letter),
      selection: TextSelection.collapsed(offset: start + letter.length),
    );
    _updatePreview();
  }
}

class _RomePanel extends StatefulWidget {
  const _RomePanel({required this.state});

  final AppState state;

  @override
  State<_RomePanel> createState() => _RomePanelState();
}

class _RomePanelState extends State<_RomePanel> {
  final _materials = TextEditingController(text: '1');

  @override
  void dispose() {
    _materials.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final city = state.cityState;
    final cityId = state.selectedCity;
    final definition = CityClient.definitions[cityId]!;
    final progress = city?.city(cityId);
    final completeBuildings = definition.buildings.keys
        .where(
          (id) =>
              (progress?.sites[id] ?? 0) >= definition.buildings[id]!.materials,
        )
        .length;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cityColor = _cityColor(cityId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: cityColor,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: cityColor.withValues(alpha: .2),
                blurRadius: 16,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                right: -14,
                bottom: -34,
                child: Icon(
                  _cityEmblem(cityId),
                  size: 150,
                  color: Colors.white.withValues(alpha: .07),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .14),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: .35),
                          ),
                        ),
                        child: Icon(
                          _cityEmblem(cityId),
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              definition.name,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              definition.subtitle,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: Colors.white.withValues(alpha: .86),
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (city != null) _GloriaBadge(amount: city.currency),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          state.activeAccountName.isEmpty
                              ? 'Deine Stadt wächst mit jeder Übung.'
                              : 'Aufbau für ${state.activeAccountName}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white.withValues(alpha: .86),
                          ),
                        ),
                      ),
                      if (city != null)
                        Text(
                          '$completeBuildings / 5 Wahrzeichen',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                  if (city != null) ...[
                    const SizedBox(height: 7),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: completeBuildings / 5,
                        minHeight: 7,
                        color: const Color(0xFFFFD98A),
                        backgroundColor: Colors.white.withValues(alpha: .18),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (state.cityStatus.isNotEmpty) ...[
          const SizedBox(height: 10),
          Card(
            color: scheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(
                    Icons.auto_awesome_outlined,
                    color: scheme.onSecondaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(state.cityStatus)),
                ],
              ),
            ),
          ),
        ],
        if (city != null)
          _cityInvestmentCard(
            state.selectedSite.isEmpty ? null : state.selectedSite,
            definition,
            progress,
            state,
          ),
        _cityJourney(state, city),
        if (city == null)
          Card(
            margin: const EdgeInsets.only(top: 12),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Icon(
                    state.activeAccountName.isEmpty
                        ? Icons.lock_outline
                        : Icons.location_city_outlined,
                    size: 40,
                    color: scheme.primary,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    state.activeAccountName.isEmpty
                        ? 'Melde dich zuerst über die Rangliste an, um dein Rom anzulegen.'
                        : 'Der Stadtplan von ${definition.name} wartet darauf, geladen zu werden.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: state.cityLoading ? null : state.loadCity,
                    icon: state.cityLoading
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.map_outlined),
                    label: Text(
                      state.cityLoading ? 'Wird geladen …' : 'Stadtplan öffnen',
                    ),
                  ),
                ],
              ),
            ),
          )
        else ...[
          const SizedBox(height: 12),
          if (progress?.complete == true)
            Card(
              color: scheme.tertiaryContainer,
              child: ListTile(
                leading: Icon(
                  Icons.emoji_events_outlined,
                  color: scheme.onTertiaryContainer,
                ),
                title: Text('${definition.name} ist vollendet!'),
                subtitle: Text(
                  cityId == CityClient.cityOrder.last
                      ? 'Das Reich hat seinen letzten großen Bauplatz vollendet.'
                      : 'Alle Wahrzeichen stehen. Die nächste Stadt ist bereit.',
                ),
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _CityMetric(
                icon: Icons.home_work_outlined,
                value: '${state.houses}',
                label: 'Häuser',
              ),
              _CityMetric(
                icon: Icons.construction_outlined,
                value: '${progress?.progress ?? 0}',
                label: 'Material gesamt',
              ),
              _CityMetric(
                icon: Icons.trending_up,
                value: '${state.totalCityHouses}',
                label: 'Asse pro Stunde',
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Stadtplan',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: state.cityLoading ? null : state.loadCity,
                icon: const Icon(Icons.refresh),
                label: const Text('Aktualisieren'),
              ),
            ],
          ),
          Text(
            'Tippe auf einen Bauplatz. Wohnhäuser füllen sich mit jedem Ausbau sichtbar.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 10),
          _InteractiveCityMap(
            key: ValueKey('map-$cityId'),
            cityId: cityId,
            definition: definition,
            progress: progress,
            selectedSite: state.selectedSite,
            onSelect: state.chooseSite,
          ),
          const SizedBox(height: 14),
          Text(
            'Bauplätze',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 760
                  ? 3
                  : constraints.maxWidth >= 500
                  ? 2
                  : 1;
              const gap = 10.0;
              final tileWidth =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final site in [
                    ...definition.housingSites,
                    ...definition.buildings.keys,
                  ])
                    SizedBox(
                      width: tileWidth,
                      child: _citySiteCard(site, definition, progress, state),
                    ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _cityJourney(AppState state, CityState? city) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Deine Reise durchs Reich',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 108,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: CityClient.cityOrder.length,
            separatorBuilder: (context, index) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Icon(Icons.chevron_right, color: scheme.outline),
            ),
            itemBuilder: (context, index) {
              final id = CityClient.cityOrder[index];
              final definition = CityClient.definitions[id]!;
              final unlocked =
                  city?.unlockedCities.contains(id) ?? id == 'rome';
              final selected = state.selectedCity == id;
              final complete = city?.city(id)?.complete ?? false;
              return SizedBox(
                width: 132,
                child: Material(
                  color: selected
                      ? scheme.primaryContainer
                      : scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(15),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(15),
                    onTap: unlocked ? () => state.selectCity(id) : null,
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(
                          color: selected
                              ? scheme.primary
                              : scheme.outlineVariant,
                          width: selected ? 2 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 35,
                            height: 35,
                            decoration: BoxDecoration(
                              color: _cityColor(id).withValues(alpha: .13),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              unlocked
                                  ? complete
                                        ? Icons.check
                                        : _cityEmblem(id)
                                  : Icons.lock_outline,
                              color: _cityColor(id),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  definition.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  complete
                                      ? 'Vollendet'
                                      : unlocked
                                      ? 'Erkunden'
                                      : 'Nach ${CityClient.definitions[CityClient.cityOrder[index - 1]]!.name}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: unlocked
                                        ? scheme.onSurfaceVariant
                                        : scheme.outline,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _citySiteCard(
    String site,
    CityDefinition definition,
    CityProgress? city,
    AppState state,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final residential = definition.housingSites.contains(site);
    final progress = city?.sites[site] ?? 0;
    final building = definition.buildings[site];
    final locked = building != null && state.houses < building.houses;
    final capacity = residential ? 400 : building!.materials;
    final complete = progress >= capacity;
    final buildingHouses = building?.houses ?? 0;
    final name = residential ? definition.housingNames[site]! : building!.name;
    final selected = state.selectedSite == site;
    final invested = progress;
    final goal = capacity;
    final ratio = (invested / goal).clamp(0.0, 1.0).toDouble();
    final subtitle = residential
        ? '${progress ~/ 20} / 20 Häuser · ${progress % 20} / 20 Material'
        : complete
        ? 'Errichtet'
        : locked
        ? 'Ab $buildingHouses Häusern'
        : '$progress/$capacity Material';
    final icon = _siteIcon(site, residential);
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: locked || complete ? null : () => state.chooseSite(site),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: selected
                          ? scheme.primary.withValues(alpha: .12)
                          : scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      locked
                          ? Icons.lock_outline
                          : complete
                          ? Icons.check_circle_outline
                          : icon,
                      color: selected ? scheme.primary : scheme.secondary,
                    ),
                  ),
                  const Spacer(),
                  if (selected)
                    Icon(Icons.radio_button_checked, color: scheme.primary)
                  else if (complete)
                    Icon(Icons.check_circle, color: scheme.tertiary)
                  else if (locked)
                    Icon(Icons.lock, color: scheme.outline, size: 18),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: complete ? 1 : ratio,
                borderRadius: BorderRadius.circular(4),
                color: complete ? scheme.tertiary : scheme.primary,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cityInvestmentCard(
    String? site,
    CityDefinition definition,
    CityProgress? progress,
    AppState state,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selectedSite = site?.isNotEmpty == true ? site : null;
    final selected = selectedSite != null;
    final residential =
        selected && definition.housingSites.contains(selectedSite);
    final building = selectedSite == null
        ? null
        : definition.buildings[selectedSite];
    final invested = selectedSite == null
        ? 0
        : progress?.sites[selectedSite] ?? 0;
    final goal = !selected ? 0 : residential ? 400 : building!.materials;
    final name = selectedSite == null
        ? null
        : residential
        ? definition.housingNames[selectedSite]!
        : building!.name;
    final locked = building != null && state.houses < building.houses;
    final details = selectedSite == null
        ? 'Wähle zuerst einen Bauplatz auf der Karte oder in der Liste weiter unten.'
        : residential
        ? invested >= goal
              ? 'Wohnviertel vollständig ausgebaut · 20 Häuser fertig'
              : '$invested/400 Materialien · ${invested ~/ 20} von 20 Häusern '
                    'fertig · ${20 - invested % 20} Material bis zum nächsten Haus'
        : '$invested/$goal Materialien · freigeschaltet ab '
              '${building!.houses} Häusern · Fertigstellung kostet zusätzlich 5 Gloria';
    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.construction_outlined, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    selected ? name! : 'Material kaufen und einsetzen',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (selected)
                  Text(
                    '$invested/$goal',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.primary,
                    ),
                  ),
              ],
            ),
            if (selected) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: (invested / goal).clamp(0.0, 1.0).toDouble(),
                borderRadius: BorderRadius.circular(4),
              ),
            ],
            const SizedBox(height: 6),
            Text(details, style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            Row(
              children: [
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: _materials,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Material',
                      hintText: '1–100',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: !selected ||
                            state.cityLoading ||
                            invested >= goal ||
                            locked
                        ? null
                        : _invest,
                    icon: const Icon(Icons.add_box_outlined),
                        label: Text(
                          selected ? 'Material einsetzen' : 'Bauplatz fehlt',
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Ein Material kostet 4 Asse.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _invest() async {
    final value = int.tryParse(_materials.text);
    if (value == null) {
      setState(() {
        widget.state.cityStatus =
            'Wähle eine ganze Materialzahl von 1 bis 100.';
      });
      return;
    }
    try {
      await widget.state.investInCity(value);
    } on ApiException catch (error) {
      widget.state.cityStatus = error.message;
    }
  }
}

class _InteractiveCityMap extends StatelessWidget {
  const _InteractiveCityMap({
    required this.cityId,
    required this.definition,
    required this.progress,
    required this.selectedSite,
    required this.onSelect,
    super.key,
  });

  final String cityId;
  final CityDefinition definition;
  final CityProgress? progress;
  final String selectedSite;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: ValueKey('map-surface-$cityId'),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: scheme.outlineVariant),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .06),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final height = width / 1.42;
              return SizedBox(
                width: width,
                height: height,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CustomPaint(
                        painter: _CityMapPainter(
                          cityId: cityId,
                          definition: definition,
                          sites: progress?.sites ?? const {},
                          color: _cityColor(cityId),
                        ),
                      ),
                      Positioned(
                        left: 10,
                        top: 9,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.surface.withValues(alpha: .9),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.explore_outlined,
                                size: 15,
                                color: _cityColor(cityId),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                definition.latinName,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(fontStyle: FontStyle.italic),
                              ),
                            ],
                          ),
                        ),
                      ),
                      for (final spot in _mapSpots())
                        Positioned(
                          left: spot.point.dx * width - 20,
                          top: spot.point.dy * height - 20,
                          child: _MapSiteMarker(
                            markerKey: ValueKey(
                              'map-site-$cityId-${spot.site}',
                            ),
                            cityId: cityId,
                            site: spot.site,
                            icon: spot.icon,
                            residential: spot.residential,
                            selected: selectedSite == spot.site,
                            progress: progress?.sites[spot.site] ?? 0,
                            goal: spot.residential
                                ? 400
                                : definition.buildings[spot.site]!.materials,
                            onTap: () => onSelect(spot.site),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _MapLegendItem(
                icon: Icons.home_work_outlined,
                color: const Color(0xFF637E58),
                label: 'Wohnviertel',
              ),
              _MapLegendItem(
                icon: Icons.account_balance_outlined,
                color: _cityColor(cityId),
                label: 'Wahrzeichen',
              ),
              const _MapLegendItem(
                icon: Icons.water_drop_outlined,
                color: Color(0xFF5E98A5),
                label: 'Fluss',
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                child: Text('Schematisch · Norden oben'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<_MapSpot> _mapSpots() {
    final layout = _cityMapLayouts[cityId]!;
    final spots = <_MapSpot>[];
    for (var index = 0; index < definition.housingSites.length; index++) {
      spots.add(
        _MapSpot(
          site: definition.housingSites[index],
          point: layout.homes[index],
          icon: Icons.home_work_outlined,
          residential: true,
        ),
      );
    }
    for (var index = 0; index < definition.buildings.keys.length; index++) {
      final site = definition.buildings.keys.elementAt(index);
      spots.add(
        _MapSpot(
          site: site,
          point: layout.landmarks[index],
          icon: _siteIcon(site, false),
          residential: false,
        ),
      );
    }
    return spots;
  }
}

class _CityMapLayout {
  const _CityMapLayout({required this.homes, required this.landmarks});

  final List<Offset> homes;
  final List<Offset> landmarks;
}

const _cityMapLayouts = {
  'rome': _CityMapLayout(
    homes: [
      Offset(.20, .55),
      Offset(.66, .28),
      Offset(.84, .32),
      Offset(.38, .80),
      Offset(.72, .62),
    ],
    landmarks: [
      Offset(.54, .47),
      Offset(.90, .82),
      Offset(.91, .55),
      Offset(.55, .73),
      Offset(.35, .39),
    ],
  ),
  'trier': _CityMapLayout(
    homes: [
      Offset(.32, .47),
      Offset(.90, .58),
      Offset(.86, .34),
      Offset(.44, .67),
      Offset(.30, .84),
    ],
    landmarks: [
      Offset(.50, .37),
      Offset(.72, .76),
      Offset(.90, .84),
      Offset(.63, .55),
      Offset(.12, .36),
    ],
  ),
  'verona': _CityMapLayout(
    homes: [
      Offset(.17, .22),
      Offset(.14, .72),
      Offset(.86, .22),
      Offset(.90, .72),
      Offset(.17, .47),
    ],
    landmarks: [
      Offset(.53, .57),
      Offset(.40, .37),
      Offset(.72, .45),
      Offset(.62, .20),
      Offset(.34, .62),
    ],
  ),
};

class _MapSpot {
  const _MapSpot({
    required this.site,
    required this.point,
    required this.icon,
    required this.residential,
  });

  final String site;
  final Offset point;
  final IconData icon;
  final bool residential;
}

class _MapLegendItem extends StatelessWidget {
  const _MapLegendItem({
    required this.icon,
    required this.color,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Chip(
    avatar: Icon(icon, size: 17, color: color),
    label: Text(label),
    visualDensity: VisualDensity.compact,
    padding: const EdgeInsets.symmetric(horizontal: 4),
  );
}

class _MapSiteMarker extends StatelessWidget {
  const _MapSiteMarker({
    required this.markerKey,
    required this.cityId,
    required this.site,
    required this.icon,
    required this.residential,
    required this.selected,
    required this.progress,
    required this.goal,
    required this.onTap,
  });

  final Key markerKey;
  final String cityId;
  final String site;
  final IconData icon;
  final bool residential;
  final bool selected;
  final int progress;
  final int goal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = residential
        ? const Color(0xFF637E58)
        : _cityColor(cityId);
    final scheme = Theme.of(context).colorScheme;
    final complete = progress >= goal;
    final name =
        CityClient.definitions[cityId]!.housingNames[site] ??
        CityClient.definitions[cityId]!.buildings[site]!.name;
    return Tooltip(
      message: '$name · $progress/$goal',
      child: Semantics(
        button: true,
        label:
            '$name, ${residential ? 'Wohnviertel' : 'Wahrzeichen'}, Ausbau $progress von $goal',
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            key: markerKey,
            width: 40,
            height: 40,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: (progress / goal).clamp(0.0, 1.0).toDouble(),
                    strokeWidth: selected ? 3 : 2,
                    backgroundColor: scheme.surface.withValues(alpha: .7),
                    color: complete ? scheme.tertiary : color,
                  ),
                ),
                Container(
                  width: selected ? 29 : 26,
                  height: selected ? 29 : 26,
                  decoration: BoxDecoration(
                    color: selected ? color : scheme.surface,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .18),
                        blurRadius: 5,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    complete ? Icons.check : icon,
                    size: 15,
                    color: selected ? Colors.white : color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CityMapPainter extends CustomPainter {
  const _CityMapPainter({
    required this.cityId,
    required this.definition,
    required this.sites,
    required this.color,
  });

  final String cityId;
  final CityDefinition definition;
  final Map<String, int> sites;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _ground);
    _drawFields(canvas, size);
    _drawContours(canvas, size);
    _drawRiver(canvas, size);
    _drawBridges(canvas, size);
    _drawCityBoundary(canvas, size);
    _drawRoads(canvas, size);
    _drawLandmarkFootprints(canvas, size);

    final layout = _cityMapLayouts[cityId]!;
    final scale = (size.width / 360).clamp(.75, 1.35).toDouble();
    for (var index = 0; index < definition.housingSites.length; index++) {
      final site = definition.housingSites[index];
      final point = layout.homes[index];
      _drawNeighborhood(
        canvas,
        Offset(point.dx * size.width, point.dy * size.height),
        (sites[site] ?? 0) / 400,
        scale,
      );
    }

    _drawCompass(canvas, size);
  }

  Color get _ground => switch (cityId) {
    'rome' => const Color(0xFFE9DFC4),
    'trier' => const Color(0xFFDDE5D2),
    'verona' => const Color(0xFFEADCC4),
    _ => const Color(0xFFE6E0D0),
  };

  Offset _point(Size size, double x, double y) =>
      Offset(size.width * x, size.height * y);

  void _drawFields(Canvas canvas, Size size) {
    final fieldColor = switch (cityId) {
      'rome' => const Color(0xFFC9AE72),
      'trier' => const Color(0xFF88A27B),
      'verona' => const Color(0xFFD2AE6D),
      _ => const Color(0xFFB7A878),
    };
    final fieldPaint = Paint()..color = fieldColor.withValues(alpha: .12);
    final parcels = switch (cityId) {
      'rome' => [
        (.04, .10, .16, .15),
        (.04, .82, .18, .16),
        (.84, .08, .12, .10),
        (.85, .86, .12, .09),
      ],
      'trier' => [
        (.03, .04, .17, .12),
        (.78, .04, .18, .11),
        (.02, .78, .18, .16),
        (.80, .88, .17, .08),
      ],
      _ => [
        (.03, .06, .16, .12),
        (.80, .06, .16, .14),
        (.03, .86, .16, .08),
        (.82, .84, .15, .12),
      ],
    };
    for (final (x, y, width, height) in parcels) {
      final rect = Rect.fromLTWH(
        size.width * x,
        size.height * y,
        size.width * width,
        size.height * height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(8)),
        fieldPaint,
      );
      final furrow = Paint()
        ..color = fieldColor.withValues(alpha: .18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      for (var line = 1; line < 4; line++) {
        canvas.drawLine(
          Offset(rect.left + rect.width * line / 4, rect.top + 2),
          Offset(rect.left + rect.width * line / 4, rect.bottom - 2),
          furrow,
        );
      }
    }
  }

  void _drawContours(Canvas canvas, Size size) {
    final hills = switch (cityId) {
      'rome' => [
        const Offset(.51, .48),
        const Offset(.61, .57),
        const Offset(.77, .31),
        const Offset(.42, .77),
      ],
      'trier' => [
        const Offset(.88, .36),
        const Offset(.83, .67),
      ],
      _ => [
        const Offset(.83, .40),
        const Offset(.82, .70),
      ],
    };
    final paint = Paint()
      ..color = color.withValues(alpha: .12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final hill in hills) {
      for (var ring = 0; ring < 3; ring++) {
        final width = size.width * (.12 + ring * .025);
        final height = size.height * (.10 + ring * .025);
        canvas.drawOval(
          Rect.fromCenter(
            center: _point(size, hill.dx, hill.dy),
            width: width,
            height: height,
          ),
          paint,
        );
      }
    }
  }

  void _drawRiver(Canvas canvas, Size size) {
    final path = Path();
    if (cityId == 'rome') {
      path
        ..moveTo(size.width * .26, -10)
        ..cubicTo(
          size.width * .39,
          size.height * .18,
          size.width * .17,
          size.height * .34,
          size.width * .28,
          size.height * .51,
        )
        ..cubicTo(
          size.width * .39,
          size.height * .68,
          size.width * .19,
          size.height * .79,
          size.width * .30,
          size.height + 10,
        );
    } else if (cityId == 'trier') {
      path
        ..moveTo(-10, size.height * .32)
        ..cubicTo(
          size.width * .23,
          size.height * .25,
          size.width * .34,
          size.height * .18,
          size.width * .53,
          size.height * .23,
        )
        ..cubicTo(
          size.width * .71,
          size.height * .29,
          size.width * .82,
          size.height * .14,
          size.width + 10,
          size.height * .19,
        );
    } else {
      path
        ..moveTo(size.width * .50, -10)
        ..cubicTo(
          size.width * .79,
          size.height * .12,
          size.width * .72,
          size.height * .27,
          size.width * .56,
          size.height * .36,
        )
        ..cubicTo(
          size.width * .34,
          size.height * .47,
          size.width * .27,
          size.height * .56,
          size.width * .36,
          size.height * .69,
        )
        ..cubicTo(
          size.width * .44,
          size.height * .82,
          size.width * .56,
          size.height * .91,
          size.width * .54,
          size.height + 10,
        );
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF668F91).withValues(alpha: .65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * .105
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF82B4B5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * .075
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFC9E0D8).withValues(alpha: .65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * .008
        ..strokeCap = StrokeCap.round,
    );
  }

  void _drawBridges(Canvas canvas, Size size) {
    final bridges = switch (cityId) {
      'rome' => [
        (const Offset(.24, .38), const Offset(.39, .38)),
        (const Offset(.24, .65), const Offset(.40, .65)),
      ],
      'trier' => [
        (const Offset(.13, .29), const Offset(.26, .40)),
      ],
      _ => [
        (const Offset(.58, .18), const Offset(.77, .29)),
      ],
    };
    final shadow = Paint()
      ..color = const Color(0xFF7C6A4D)
      ..strokeWidth = size.width * .035
      ..strokeCap = StrokeCap.round;
    final stone = Paint()
      ..color = const Color(0xFFF0E1BF)
      ..strokeWidth = size.width * .022
      ..strokeCap = StrokeCap.round;
    for (final (start, end) in bridges) {
      canvas.drawLine(
        _point(size, start.dx, start.dy),
        _point(size, end.dx, end.dy),
        shadow,
      );
      canvas.drawLine(
        _point(size, start.dx, start.dy),
        _point(size, end.dx, end.dy),
        stone,
      );
    }
  }

  void _drawCityBoundary(Canvas canvas, Size size) {
    final boundary = Paint()
      ..color = color.withValues(alpha: .31)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * .008;
    if (cityId == 'rome') {
      final wall = Path()
        ..moveTo(size.width * .36, size.height * .18)
        ..quadraticBezierTo(
          size.width * .69,
          size.height * .11,
          size.width * .84,
          size.height * .37,
        )
        ..quadraticBezierTo(
          size.width * .94,
          size.height * .68,
          size.width * .70,
          size.height * .86,
        )
        ..quadraticBezierTo(
          size.width * .42,
          size.height * .91,
          size.width * .34,
          size.height * .63,
        )
        ..close();
      canvas.drawPath(wall, boundary);
    } else if (cityId == 'trier') {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            size.width * .32,
            size.height * .32,
            size.width * .81,
            size.height * .86,
          ),
          const Radius.circular(12),
        ),
        boundary,
      );
    } else {
      canvas.drawOval(
        Rect.fromLTRB(
          size.width * .22,
          size.height * .19,
          size.width * .82,
          size.height * .83,
        ),
        boundary,
      );
    }
  }

  void _drawRoads(Canvas canvas, Size size) {
    final road = Paint()
      ..color = const Color(0xFFF5EBD4).withValues(alpha: .96)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * .018
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final line = Paint()
      ..color = const Color(0xFFB49C73).withValues(alpha: .75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * .003
      ..strokeCap = StrokeCap.round;
    final roads = switch (cityId) {
      'rome' => [
        Path()
          ..moveTo(size.width * .40, size.height * .32)
          ..quadraticBezierTo(
            size.width * .47,
            size.height * .40,
            size.width * .54,
            size.height * .47,
          )
          ..lineTo(size.width * .91, size.height * .55),
        Path()
          ..moveTo(size.width * .54, size.height * .47)
          ..quadraticBezierTo(
            size.width * .52,
            size.height * .61,
            size.width * .55,
            size.height * .73,
          )
          ..lineTo(size.width * .88, size.height * .90),
        Path()
          ..moveTo(size.width * .46, size.height * .45)
          ..quadraticBezierTo(
            size.width * .60,
            size.height * .34,
            size.width * .78,
            size.height * .31,
          ),
      ],
      'trier' => [
        Path()
          ..moveTo(size.width * .52, size.height * .34)
          ..lineTo(size.width * .53, size.height * .84),
        Path()
          ..moveTo(size.width * .34, size.height * .52)
          ..lineTo(size.width * .79, size.height * .52),
        Path()
          ..moveTo(size.width * .40, size.height * .70)
          ..lineTo(size.width * .76, size.height * .70),
        Path()
          ..moveTo(size.width * .20, size.height * .35)
          ..quadraticBezierTo(
            size.width * .30,
            size.height * .46,
            size.width * .39,
            size.height * .53,
          ),
      ],
      _ => [
        Path()
          ..moveTo(size.width * .53, size.height * .57)
          ..quadraticBezierTo(
            size.width * .47,
            size.height * .43,
            size.width * .40,
            size.height * .37,
          )
          ..lineTo(size.width * .28, size.height * .28),
        Path()
          ..moveTo(size.width * .53, size.height * .57)
          ..quadraticBezierTo(
            size.width * .67,
            size.height * .53,
            size.width * .72,
            size.height * .45,
          )
          ..lineTo(size.width * .84, size.height * .38),
        Path()
          ..moveTo(size.width * .53, size.height * .57)
          ..quadraticBezierTo(
            size.width * .51,
            size.height * .72,
            size.width * .42,
            size.height * .81,
          ),
      ],
    };
    for (final path in roads) {
      canvas
        ..drawPath(path, road)
        ..drawPath(path, line);
    }
  }

  void _drawLandmarkFootprints(Canvas canvas, Size size) {
    final fill = Paint()..color = color.withValues(alpha: .16);
    final outline = Paint()
      ..color = color.withValues(alpha: .56)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;

    void block(Offset center, double width, double height) {
      final rect = Rect.fromCenter(
        center: _point(size, center.dx, center.dy),
        width: size.width * width,
        height: size.height * height,
      );
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(3)),
          fill,
        )
        ..drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(3)),
          outline,
        );
    }

    void oval(Offset center, double width, double height) {
      final rect = Rect.fromCenter(
        center: _point(size, center.dx, center.dy),
        width: size.width * width,
        height: size.height * height,
      );
      canvas
        ..drawOval(rect, fill)
        ..drawOval(rect, outline);
      canvas.drawOval(
        rect.deflate(size.width * .012),
        Paint()
          ..color = color.withValues(alpha: .48)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }

    void gate(Offset center) {
      final point = _point(size, center.dx, center.dy);
      final rect = Rect.fromCenter(
        center: point,
        width: size.width * .07,
        height: size.height * .055,
      );
      canvas
        ..drawRect(rect, fill)
        ..drawRect(rect, outline)
        ..drawCircle(
          point.translate(-rect.width * .44, 0),
          size.width * .014,
          fill,
        )
        ..drawCircle(
          point.translate(rect.width * .44, 0),
          size.width * .014,
          fill,
        );
    }

    if (cityId == 'rome') {
      block(const Offset(.54, .47), .14, .07);
      block(const Offset(.90, .82), .10, .075);
      oval(const Offset(.91, .55), .10, .10);
      oval(const Offset(.55, .73), .15, .055);
      oval(const Offset(.35, .39), .065, .065);
    } else if (cityId == 'trier') {
      gate(const Offset(.50, .37));
      block(const Offset(.72, .76), .13, .085);
      oval(const Offset(.90, .84), .095, .09);
      block(const Offset(.63, .55), .13, .055);
      block(const Offset(.12, .36), .09, .035);
    } else {
      oval(const Offset(.53, .57), .13, .11);
      gate(const Offset(.40, .37));
      oval(const Offset(.72, .45), .09, .07);
      block(const Offset(.62, .20), .10, .035);
      gate(const Offset(.34, .62));
    }
  }

  void _drawNeighborhood(
    Canvas canvas,
    Offset anchor,
    double ratio,
    double scale,
  ) {
    final houseOffsets = switch (cityId) {
      'rome' => [
        const Offset(-18, 10),
        const Offset(-7, 15),
        const Offset(5, 12),
        const Offset(17, 18),
        const Offset(-10, 25),
        const Offset(5, 27),
      ],
      'trier' => [
        const Offset(-17, 10),
        const Offset(-5, 10),
        const Offset(7, 10),
        const Offset(-17, 22),
        const Offset(-5, 22),
        const Offset(7, 22),
      ],
      _ => [
        const Offset(-15, 10),
        const Offset(-2, 10),
        const Offset(11, 10),
        const Offset(-12, 22),
        const Offset(1, 22),
        const Offset(14, 22),
      ],
    };
    for (var index = 0; index < houseOffsets.length; index++) {
      final fraction = (ratio * houseOffsets.length - index).clamp(0.0, 1.0);
      _drawHouse(canvas, anchor + houseOffsets[index] * scale, fraction, scale);
    }
  }

  void _drawHouse(
    Canvas canvas,
    Offset center,
    double progress,
    double scale,
  ) {
    final width = 8.0 * scale;
    final height = 7.0 * scale;
    final wall = Rect.fromCenter(
      center: center + const Offset(0, 2),
      width: width,
      height: height,
    );
    final roof = Path()
      ..moveTo(center.dx - width / 2 - 1, center.dy - 1)
      ..lineTo(center.dx, center.dy - height / 2 - 2)
      ..lineTo(center.dx + width / 2 + 1, center.dy - 1)
      ..close();
    final completedWall = switch (cityId) {
      'rome' => const Color(0xFFD2C39F),
      'trier' => const Color(0xFFC9D2B9),
      _ => const Color(0xFFD8BEA7),
    };
    final wallColor = Color.lerp(
      const Color(0xFFAAA38C),
      completedWall,
      progress,
    )!;
    final roofColor = Color.lerp(
      const Color(0xFF9B775B),
      cityId == 'trier'
          ? const Color(0xFF674F43)
          : const Color(0xFF954F3C),
      progress,
    )!;
    canvas.drawRect(wall, Paint()..color = wallColor);
    canvas.drawPath(roof, Paint()..color = roofColor);
    canvas.drawRect(
      Rect.fromCenter(
        center: center + const Offset(0, 2),
        width: width * .18,
        height: height * .38,
      ),
      Paint()..color = const Color(0xFFF4D897).withValues(alpha: progress),
    );
  }

  void _drawCompass(Canvas canvas, Size size) {
    final center = _point(size, .94, .88);
    final radius = size.width * .035;
    final disk = Paint()..color = const Color(0xFFF6F0E2).withValues(alpha: .9);
    final outline = Paint()
      ..color = color.withValues(alpha: .65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas
      ..drawCircle(center, radius, disk)
      ..drawCircle(center, radius, outline);
    final needle = Path()
      ..moveTo(center.dx, center.dy - radius * .75)
      ..lineTo(center.dx + radius * .22, center.dy)
      ..lineTo(center.dx, center.dy + radius * .1)
      ..lineTo(center.dx - radius * .22, center.dy)
      ..close();
    canvas.drawPath(needle, Paint()..color = color);
    final text = TextPainter(
      text: const TextSpan(
        text: 'N',
        style: TextStyle(
          color: Color(0xFF443C30),
          fontSize: 9,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(
      canvas,
      Offset(center.dx - text.width / 2, center.dy - radius - text.height - 2),
    );
  }

  @override
  bool shouldRepaint(covariant _CityMapPainter oldDelegate) =>
      cityId != oldDelegate.cityId ||
      sites != oldDelegate.sites ||
      color != oldDelegate.color;
}

Color _cityColor(String cityId) => switch (cityId) {
  'rome' => const Color(0xFF8A4535),
  'trier' => const Color(0xFF496C65),
  'verona' => const Color(0xFF9C5C43),
  _ => const Color(0xFF70584A),
};

IconData _cityEmblem(String cityId) => switch (cityId) {
  'rome' => Icons.account_balance,
  'trier' => Icons.architecture,
  'verona' => Icons.stadium_outlined,
  _ => Icons.location_city,
};

IconData _siteIcon(String site, bool residential) {
  if (residential) return Icons.home_work_outlined;
  return switch (site) {
    'forum' => Icons.account_balance_outlined,
    'thermae' || 'thermae-trier' => Icons.bathtub_outlined,
    'colosseum' || 'amphitheater' => Icons.stadium_outlined,
    'circus' => Icons.flag_outlined,
    'pantheon' || 'basilica' => Icons.temple_buddhist_outlined,
    'porta-nigra' || 'porta-borsari' || 'arco-gavi' => Icons.architecture,
    'roemerbruecke' || 'ponte-pietra' => Icons.alt_route,
    'arena' => Icons.stadium_outlined,
    'teatro-romano' => Icons.theater_comedy_outlined,
    _ => Icons.foundation_outlined,
  };
}

class _GloriaBadge extends StatelessWidget {
  const _GloriaBadge({required this.amount});

  final int amount;

  @override
  Widget build(BuildContext context) {
    final onPrimary = Theme.of(context).colorScheme.onPrimary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: onPrimary.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: onPrimary.withValues(alpha: .3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.auto_awesome, color: onPrimary, size: 18),
          const SizedBox(width: 6),
          Text(
            '$amount Gloria',
            style: TextStyle(color: onPrimary, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _CityMetric extends StatelessWidget {
  const _CityMetric({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: scheme.primary),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              Text(label, style: Theme.of(context).textTheme.labelSmall),
            ],
          ),
        ],
      ),
    );
  }
}

class _LeaderboardPanel extends StatefulWidget {
  const _LeaderboardPanel({required this.state});

  final AppState state;

  @override
  State<_LeaderboardPanel> createState() => _LeaderboardPanelState();
}

class _LeaderboardPanelState extends State<_LeaderboardPanel> {
  late final TextEditingController _name = TextEditingController(
    text: widget.state.activeAccountName,
  );
  late final TextEditingController _board = TextEditingController(
    text: widget.state.activeBoard,
  );

  @override
  void dispose() {
    _name.dispose();
    _board.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Rangliste', style: Theme.of(context).textTheme.titleLarge),
            const Text(
              'Verwende einen Spitznamen (keinen echten Namen!) und den '
              'Klassencode deiner Lehrkraft. Derselbe Code meldet dich auf '
              'anderen Geräten wieder an.',
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _name,
              maxLength: 16,
              decoration: const InputDecoration(labelText: 'Spitzname'),
              textCapitalization: TextCapitalization.none,
            ),
            TextField(
              controller: _board,
              maxLength: 24,
              decoration: const InputDecoration(labelText: 'Klassencode'),
              textCapitalization: TextCapitalization.none,
            ),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: state.leaderboardLoading ? null : _join,
                  child: const Text('Mitmachen'),
                ),
                OutlinedButton(
                  onPressed: state.leaderboardLoading
                      ? null
                      : state.loadLeaderboard,
                  child: const Text('Aktualisieren'),
                ),
              ],
            ),
            if (state.leaderboardLoading)
              const Padding(
                padding: EdgeInsets.all(12),
                child: LinearProgressIndicator(),
              ),
            if (state.leaderboardStatus.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(state.leaderboardStatus),
              ),
            const SizedBox(height: 8),
            ...state.leaderboardRows.asMap().entries.map((entry) {
              final rank = entry.key + 1;
              final row = entry.value;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Text(
                  rank <= 3 ? ['🥇', '🥈', '🥉'][rank - 1] : '$rank.',
                ),
                title: Text(row.name),
                subtitle: Text(
                  'Stadtfortschritt: ${row.cityProgress} Materialien',
                ),
                trailing: Text('${row.score} Asse'),
              );
            }),
          ],
        ),
      ),
    );
  }

  Future<void> _join() async {
    try {
      await widget.state.submitNameAndBoard(_name.text, _board.text);
    } on ApiException catch (error) {
      widget.state.leaderboardStatus = error.message;
      if (mounted) setState(() {});
    }
  }
}

class _DownloadsPanel extends StatelessWidget {
  const _DownloadsPanel();

  static const _releaseUrl =
      'https://github.com/3sess-tm/tempo-tempo/releases/tag/nightly';
  static const _downloads = [
    (
      name: 'Android',
      detail: 'APK · direkt auf Android installierbar',
      file: 'tempo-tempo-android.apk',
      button: 'APK herunterladen',
      icon: Icons.android,
      note: 'Zum Installieren den Download in Android öffnen.',
    ),
    (
      name: 'Windows',
      detail: '64-Bit · ZIP mit tempo_tempo.exe und Laufzeitdateien',
      file: 'tempo-tempo-windows-x64.zip',
      button: 'ZIP herunterladen',
      icon: Icons.desktop_windows_outlined,
      note: 'ZIP entpacken und tempo_tempo.exe starten.',
    ),
    (
      name: 'Linux',
      detail: '64-Bit · TAR.GZ-Paket (GTK 3 erforderlich)',
      file: 'tempo-tempo-linux-x64.tar.gz',
      button: 'TAR.GZ herunterladen',
      icon: Icons.computer_outlined,
      note: 'GTK 3 installieren, Archiv entpacken und ./tempo_tempo starten.',
    ),
    (
      name: 'macOS',
      detail: 'Apple Silicon · ZIP mit App',
      file: 'tempo-tempo-macos-arm64.zip',
      button: 'App herunterladen',
      icon: Icons.laptop_mac_outlined,
      note:
          'Nicht notarisiert: Beim ersten Start ggf. im Finder per Ctrl-Klick öffnen.',
    ),
    (
      name: 'iOS Simulator',
      detail: 'Unsigned · nur für den Simulator, nicht für iPhone/iPad',
      file: 'tempo-tempo-ios-simulator.zip',
      button: 'Simulator-App herunterladen',
      icon: Icons.phone_iphone_outlined,
      note:
          'Eine installierbare iPhone-App erfordert Apple-Signierung und ist hier nicht enthalten.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'tempo, tempo für deine Geräte',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Nightly-Builds werden bei jedem Update von main neu erstellt. '
              'Sie enthalten den aktuellen Entwicklungsstand und können sich '
              'noch ändern.',
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 820 ? 2 : 1;
                const gap = 10.0;
                final width =
                    (constraints.maxWidth - gap * (columns - 1)) / columns;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final download in _downloads)
                      SizedBox(
                        width: width,
                        child: _DownloadCard(download: download),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Card(
              color: scheme.secondaryContainer,
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'Android-Hinweis: APK-Updates müssen mit demselben '
                  'Upload-Keystore signiert sein. Der automatische Build '
                  'benötigt deshalb einmalig die Android-Signierungs-Secrets '
                  'des Projekts. iOS-Simulatorpakete lassen sich nicht auf '
                  'echten iPhones installieren.',
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _openRelease(context, _releaseUrl),
                icon: const Icon(Icons.open_in_new),
                label: const Text('Alle Dateien und Versionshinweise'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> _openRelease(BuildContext context, String url) async {
    final opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Der Download-Link konnte nicht geöffnet werden.'),
        ),
      );
    }
  }
}

class _DownloadCard extends StatelessWidget {
  const _DownloadCard({required this.download});

  final ({
    String name,
    String detail,
    String file,
    String button,
    IconData icon,
    String note,
  })
  download;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final url =
        'https://github.com/3sess-tm/tempo-tempo/releases/download/nightly/${download.file}';
    return Card(
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(download.icon, color: scheme.primary, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    download.name,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(download.detail),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: () => _DownloadsPanel._openRelease(context, url),
              icon: const Icon(Icons.download),
              label: Text(download.button),
            ),
            const SizedBox(height: 4),
            Text(
              download.note,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _HelpPanel extends StatelessWidget {
  const _HelpPanel({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Hilfe', style: Theme.of(context).textTheme.titleLarge),
          const _HelpSection(
            title: 'Die Drehscheibe',
            text:
                'Der mittlere Ring wählt ein Verb oder Substantiv, der '
                'äußere Ring Tempus oder Kasus. Die Zeilen im Fenster '
                'stehen für Personen beziehungsweise Numeri. Tippe auf '
                'eine Zeile, um die Form aufzudecken; ein zweiter Tipp '
                'verdeckt sie wieder.',
          ),
          const _HelpSection(
            title: 'Übungen und Münzen',
            text:
                'Gib bei „Deutsch → Latein“ die Form ein oder stelle '
                'sie auf der Scheibe ein und tippe die passende Zeile. '
                'Drei Fehlversuche geben Hinweise, beim vierten wird die '
                'Lösung gezeigt und es werden bis zu 4 Asse abgezogen. '
                'Mit allen Längenstrichen aus dem Kopf gibt es 4 Asse; '
                'sonst meist 2. „Form bestimmen“ bringt 2 Asse. Eine '
                'Serie von fünf richtigen Antworten gibt 2 Bonusasse, '
                'das Tagesziel 5.',
          ),
          const _HelpSection(
            title: 'Verbformen',
            text:
                'Präsens und Perfekt haben unterschiedliche '
                'Personalendungen. Imperfekt und Plusquamperfekt '
                'bezeichnen Vergangenheit; Futur I und II die Zukunft. '
                'Die farbigen Segmente unterscheiden Stamm, Bindevokal, '
                'Tempuszeichen und Endung.',
          ),
          const _HelpSection(
            title: 'Substantive',
            text:
                'Wähle oben die Wortart „Substantive“. Der Genitiv '
                'Singular hilft, Deklination und Stamm zu erkennen. '
                'Neutra haben im Nominativ, Akkusativ und Vokativ die '
                'gleiche Form; vollständige Formen stehen im Katalog.',
          ),
          const _HelpSection(
            title: 'Eigene Verben und Shop',
            text:
                'Eigene Verben benötigen Infinitiv, 1. Person Singular '
                'Präsens, 1. Person Singular Perfekt und eine deutsche '
                'Bedeutung. Prüfe die Vorschau und passe deutsche Formen '
                'bei Bedarf an. Teilen-Codes enthalten die Verbliste. '
                'Shop-Käufe bleiben lokal in diesem Browser.',
          ),
          const _HelpSection(
            title: 'Rom und Rangliste',
            text:
                'Mit einem Spitznamen und Klassencode speicherst du '
                'Ranglistenstand und Stadt. 20 Materialien ergeben ein '
                'Haus und 1 Gloria; besondere Gebäude benötigen Häuser, '
                'Material und 5 Gloria. Häuser erzeugen je 1 As Steuer '
                'pro Stunde, solange die Seite sichtbar geöffnet ist.',
          ),
          const _VoiceSettings(),
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: () => _requestDeletion(context),
            icon: const Icon(Icons.mail_outline),
            label: const Text('Datenlöschung per E-Mail anfragen'),
          ),
        ],
      ),
    ),
  );

  Future<void> _requestDeletion(BuildContext context) async {
    await Clipboard.setData(
      const ClipboardData(
        text:
            'mailto:latin@cozmo-city.com?subject=Anfrage zur Löschung meines Spielkontos',
      ),
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'E-Mail-Adresse kopiert: latin@cozmo-city.com. '
            'Bitte sende deine Löschanfrage mit Klassencode und Spitzname.',
          ),
        ),
      );
    }
  }
}

class _HelpSection extends StatelessWidget {
  const _HelpSection({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    title: Text(title),
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Align(alignment: Alignment.centerLeft, child: Text(text)),
      ),
    ],
  );
}

class _VoiceSettings extends StatelessWidget {
  const _VoiceSettings();

  @override
  Widget build(BuildContext context) {
    final app = context
        .findAncestorStateOfType<_TempoHomeState>()
        ?.widget
        .state;
    if (app == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Vorlesen', style: Theme.of(context).textTheme.titleMedium),
        Wrap(
          spacing: 6,
          children: [
            for (final (value, label) in [
              ('off', 'aus'),
              ('f', 'weiblich'),
              ('m', 'männlich'),
            ])
              ChoiceChip(
                selected: app.voiceGender == value,
                label: Text(label),
                onSelected: (_) => app.setVoiceGender(value),
              ),
          ],
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final (value, label) in [
              ('heiter', 'heiter & jung'),
              ('ruhig', 'ruhig'),
            ])
              ChoiceChip(
                selected: app.voiceStyle == value,
                label: Text(label),
                onSelected: (_) => app.setVoiceStyle(value),
              ),
          ],
        ),
        if (app.availableVoices.isNotEmpty)
          DropdownButton<String>(
            value:
                app.selectedVoice.isEmpty ||
                    !app.availableVoices.contains(app.selectedVoice)
                ? ''
                : app.selectedVoice,
            items: [
              const DropdownMenuItem(
                value: '',
                child: Text('Automatisch passende Stimme'),
              ),
              ...app.availableVoices.map(
                (voice) => DropdownMenuItem(value: voice, child: Text(voice)),
              ),
            ],
            onChanged: (value) {
              if (value != null) app.setVoice(value);
            },
          ),
        Text(
          'Klassische Aussprache: c wie k, v wie w. '
          'Das Vorlesen nutzt die deutschen Stimmen des Browsers.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

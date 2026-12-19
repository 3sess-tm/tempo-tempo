import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tempo_tempo/app_services.dart';
import 'package:tempo_tempo/app_state.dart';
import 'package:tempo_tempo/game_data.dart';
import 'package:tempo_tempo/main.dart';
import 'package:tempo_tempo/wheel_widget.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late GameCatalog catalog;
  setUpAll(() async {
    catalog = await GameCatalog.load();
  });

  testWidgets('mobile wheel controls, dragging, and city layout work', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'drehscheibe-intro-tempo, tempo – fit in Formen': '1',
    });
    await tester.pumpWidget(const TempoApp());
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(seconds: 2));

    expect(find.text('tempo, tempo'), findsOneWidget);
    expect(find.text('Deutsch → Latein'), findsOneWidget);
    await tester.tap(find.byTooltip('Navigation öffnen'));
    await tester.pumpAndSettle();
    expect(find.text('Üben'), findsOneWidget);
    final wheelPrompt = find.text('Gesucht für diese Runde');
    final wheelWidgetFinder = find.byKey(const ValueKey('wheel-widget'));
    expect(wheelPrompt, findsOneWidget);
    expect(
      tester.getTopLeft(wheelPrompt).dy,
      lessThan(tester.getTopLeft(wheelWidgetFinder).dy),
    );
    await tester.ensureVisible(find.text('Bestimmen'));
    await tester.tap(find.text('Bestimmen'));
    await tester.pumpAndSettle();
    expect(find.text('Form bestimmen'), findsOneWidget);
    final home = tester.widget<TempoHome>(find.byType(TempoHome));
    final prompt = find.ancestor(
      of: find.text('Bestimme diese Form'),
      matching: find.byType(Container),
    ).first;
    final form = home.state.identificationForm!;
    final detail = home.state.data.isDeclension
        ? '${home.state.data.tenses[form.tense]} · '
              '${home.state.data.persons[form.person]}'
        : home.state.data.tenses[form.tense];
    expect(
      find.descendant(of: prompt, matching: find.text(detail)),
      findsNothing,
    );

    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    await tester.pump();
    final narrowLayoutError = tester.takeException();
    expect(narrowLayoutError, isNull);

    final collapse = find.widgetWithText(TextButton, 'Scheibe einklappen');
    await tester.ensureVisible(collapse);
    await tester.tap(collapse);
    await tester.pumpAndSettle();
    expect(find.text('Drehscheibe eingeklappt'), findsOneWidget);

    final restore = find.text('Anzeigen');
    await tester.ensureVisible(restore);
    await tester.tap(restore);
    await tester.pumpAndSettle();
    final wheelFinder = find.byKey(const ValueKey('wheel-widget'));
    expect(wheelFinder, findsOneWidget);

    final snapChip = find.widgetWithText(FilterChip, 'Einrasten');
    await tester.ensureVisible(snapChip);
    await tester.tap(snapChip);
    await tester.pump();
    await tester.ensureVisible(wheelFinder);
    final scrollable = tester.state<ScrollableState>(
      find.byType(Scrollable).first,
    );
    final startOffset = scrollable.position.pixels;
    final wheel = tester.getRect(wheelFinder);
    final rotationBefore = _wheelPainter(tester).rotationA;
    await tester.dragFrom(
      Offset(wheel.center.dx + wheel.width * .42, wheel.center.dy),
      const Offset(0, 40),
    );
    await tester.pump();

    expect(_wheelPainter(tester).rotationA, isNot(rotationBefore));
    expect(scrollable.position.pixels, startOffset);

    final state = tester.widget<TempoHome>(find.byType(TempoHome)).state;
    state.activeTab = 'rome';
    state.cityState = const CityState(
      currency: 12,
      cities: {
        'rome': CityProgress(
          progress: 3100,
          sites: {
            'insula-1': 400,
            'insula-2': 400,
            'insula-3': 400,
            'insula-4': 400,
            'insula-5': 0,
            'forum': 100,
            'thermae': 200,
            'colosseum': 300,
            'circus': 400,
            'pantheon': 500,
          },
          complete: true,
        ),
        'trier': CityProgress(progress: 0, sites: {}, complete: false),
        'verona': CityProgress(progress: 0, sites: {}, complete: false),
      },
      unlockedCities: ['rome', 'trier', 'verona'],
    );
    state.notifyListeners();
    await tester.pump();

    expect(find.text('Rom'), findsWidgets);
    expect(find.text('Material kaufen und einsetzen'), findsOneWidget);
    expect(
      find.text(
        'Wähle zuerst einen Bauplatz auf der Karte oder in der Liste weiter unten.',
      ),
      findsOneWidget,
    );
    expect(find.text('Bauplatz fehlt'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Material kaufen und einsetzen')).dy,
      lessThan(tester.getTopLeft(find.text('Stadtplan')).dy),
    );
    expect(find.text('Stadtplan'), findsOneWidget);
    expect(find.text('Vicus Tiber'), findsOneWidget);
    expect(find.text('Forum Romanum'), findsOneWidget);
    final romeMap = find.byKey(const ValueKey('map-surface-rome'));
    final forumMarker = find.byKey(
      const ValueKey('map-site-rome-forum'),
    );
    expect(forumMarker, findsOneWidget);
    final romeForumY =
        (tester.getCenter(forumMarker).dy - tester.getTopLeft(romeMap).dy) /
        tester.getRect(romeMap).height;

    final trier = find.text('Trier');
    await tester.ensureVisible(trier);
    await tester.tap(trier);
    await tester.pump();
    expect(find.text('Augusta Treverorum'), findsWidgets);
    expect(find.text('Porta Nigra'), findsOneWidget);
    final trierMap = find.byKey(const ValueKey('map-surface-trier'));
    final portaMarker = find.byKey(
      const ValueKey('map-site-trier-porta-nigra'),
    );
    expect(portaMarker, findsOneWidget);
    final trierPortaY =
        (tester.getCenter(portaMarker).dy - tester.getTopLeft(trierMap).dy) /
        tester.getRect(trierMap).height;
    expect((romeForumY - trierPortaY).abs(), greaterThan(.03));

    final verona = find.text('Verona');
    await tester.ensureVisible(verona);
    await tester.tap(verona);
    await tester.pump();
    expect(find.text('Verona Augusta'), findsWidgets);
    expect(
      find.byKey(const ValueKey('map-site-verona-arena')),
      findsOneWidget,
    );

    state.updateTab('downloads');
    await tester.pump();
    expect(find.text('tempo, tempo für deine Geräte'), findsOneWidget);
    expect(find.text('Android'), findsOneWidget);
    expect(find.text('Windows'), findsOneWidget);
    expect(find.text('iOS Simulator'), findsOneWidget);
    for (final footerLink in ['Impressum', 'Kontakt', 'GitHub']) {
      final link = find.text(footerLink);
      await tester.ensureVisible(link);
      expect(link, findsOneWidget);
    }

    final layoutError = tester.takeException();
    expect(layoutError, isNull);
  });

  testWidgets('tapping wheel segments selects them under the pointer', (
    tester,
  ) async {
    final state = AppState(
      leaderboard: LeaderboardClient(),
      city: CityClient(),
    );
    addTearDown(state.dispose);
    state.catalog = catalog;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 360,
              child: WheelWidget(
                key: const ValueKey('tap-wheel'),
                state: state,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final wheel = tester.getRect(find.byKey(const ValueKey('tap-wheel')));
    final center = wheel.center;

    const verbIndex = 2;
    final verbStep = 360 / state.data.verbs.length;
    final verbAngle = verbStep * verbIndex * math.pi / 180;
    await tester.tapAt(
      Offset(
        center.dx + wheel.width * .3375 * math.sin(verbAngle),
        center.dy - wheel.height * .3375 * math.cos(verbAngle),
      ),
    );
    await tester.pumpAndSettle();
    expect(state.selectedVerb, verbIndex);
    expect(state.innerRotation, closeTo(-verbStep * verbIndex, .001));

    const tenseIndex = 2;
    final tenseStep = 360 / state.data.tenses.length;
    final tenseAngle = tenseStep * tenseIndex * math.pi / 180;
    await tester.tapAt(
      Offset(
        center.dx + wheel.width * .4425 * math.sin(tenseAngle),
        center.dy - wheel.height * .4425 * math.cos(tenseAngle),
      ),
    );
    await tester.pumpAndSettle();
    expect(state.selectedTense, tenseIndex);
    expect(state.outerRotation, closeTo(-60 * tenseIndex, .001));
    expect(tester.takeException(), isNull);
  });

  testWidgets('noun wheel keeps Singular on one line', (tester) async {
    final state = AppState(
      leaderboard: LeaderboardClient(),
      city: CityClient(),
    );
    addTearDown(state.dispose);
    state.catalog = catalog;
    state.isNounMode = true;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 280,
            height: 280,
            child: WheelWidget(state: state),
          ),
        ),
      ),
    );
    await tester.pump();

    final singular = tester.widget<Text>(find.text('Singular'));
    expect(singular.maxLines, 1);
    expect(singular.softWrap, isFalse);
    expect(tester.takeException(), isNull);
  });
}

WheelPainter _wheelPainter(WidgetTester tester) {
  final customPaints = tester.widgetList<CustomPaint>(
    find.descendant(
      of: find.byKey(const ValueKey('wheel-widget')),
      matching: find.byType(CustomPaint),
    ),
  );
  return customPaints
      .map((customPaint) => customPaint.painter)
      .whereType<WheelPainter>()
      .single;
}

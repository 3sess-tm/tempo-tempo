import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'game_data.dart';

class WheelWidget extends StatefulWidget {
  const WheelWidget({required this.state, super.key});

  final AppState state;

  @override
  State<WheelWidget> createState() => _WheelWidgetState();
}

class _WheelWidgetState extends State<WheelWidget> {
  double? _lastAngle;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.state.wheelChanges,
    builder: (context, _) {
      final state = widget.state;
      final data = state.data;
      final colors = state.activePalette;
      return AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest.shortestSide;
            final textScale = size / 380;
            return RawGestureDetector(
              gestures: {
                _WheelRingGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      _WheelRingGestureRecognizer
                    >(_WheelRingGestureRecognizer.new, (recognizer) {
                      recognizer
                        ..wheelSize = size
                        ..onStart = (ring, point) {
                          _lastAngle = _angle(
                            point,
                            Offset(size / 2, size / 2),
                          );
                        }
                        ..onUpdate = (ring, point) {
                          final last = _lastAngle;
                          if (last == null) return;
                          final angle = _angle(
                            point,
                            Offset(size / 2, size / 2),
                          );
                          var delta = angle - last;
                          if (delta > 180) delta -= 360;
                          if (delta < -180) delta += 360;
                          _lastAngle = angle;
                          state.rotateRing(ring, delta);
                        }
                        ..onTap = (ring, point) {
                          _selectSegmentAt(state, ring, point, size);
                        }
                        ..onEnd = (ring) {
                          _lastAngle = null;
                          state.finishRotation(ring);
                        }
                        ..onCancel = (ring) {
                          _lastAngle = null;
                          state.finishRotation(ring);
                        };
                    }),
              },
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: Size(size, size),
                    painter: WheelPainter(
                      data: data,
                      selectedVerb: state.selectedVerb,
                      selectedTense: state.selectedTense,
                      rotationA: state.outerRotation,
                      rotationB: state.innerRotation,
                      colors: colors,
                      textScale: textScale,
                    ),
                  ),
                  SizedBox(
                    width: size * .56,
                    height: size * .56,
                    child: _WheelCenter(state: state),
                  ),
                ],
              ),
            );
          },
        ),
      );
    },
  );

  double _angle(Offset point, Offset center) =>
      math.atan2(point.dx - center.dx, center.dy - point.dy) * 180 / math.pi;

  void _selectSegmentAt(
    AppState state,
    String ring,
    Offset point,
    double size,
  ) {
    final center = Offset(size / 2, size / 2);
    final angle = _angle(point, center);
    final rotation = ring == 'A' ? state.outerRotation : state.innerRotation;
    final count = ring == 'A'
        ? state.data.tenses.length
        : state.data.verbs.length;
    final step = 360 / count;
    final index = ((angle - rotation) / step).round() % count;
    state.selectWheelSegment(ring, (index + count) % count);
  }
}

class _WheelRingGestureRecognizer extends OneSequenceGestureRecognizer {
  double wheelSize = 0;
  void Function(String ring, Offset point)? onStart;
  void Function(String ring, Offset point)? onUpdate;
  void Function(String ring, Offset point)? onTap;
  void Function(String ring)? onEnd;
  void Function(String ring)? onCancel;

  int? _activePointer;
  String? _activeRing;
  Offset? _startPosition;
  bool _didMove = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_activePointer != null || wheelSize <= 0) return;
    final center = Offset(wheelSize / 2, wheelSize / 2);
    final radius = (event.localPosition - center).distance / wheelSize * 200;
    if (radius < 58 || radius > 102) return;

    _activePointer = event.pointer;
    _activeRing = radius > 78 ? 'A' : 'B';
    _startPosition = event.localPosition;
    _didMove = false;
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
    onStart?.call(_activeRing!, event.localPosition);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _activePointer) return;
    if (event is PointerMoveEvent) {
      if (!_didMove) {
        if ((event.localPosition - _startPosition!).distance <= kTouchSlop) {
          return;
        }
        _didMove = true;
      }
      final ring = _activeRing;
      if (ring != null) onUpdate?.call(ring, event.localPosition);
    } else if (event is PointerUpEvent) {
      _finish(event.pointer, cancelled: false);
    } else if (event is PointerCancelEvent) {
      _finish(event.pointer, cancelled: true);
    }
  }

  void _finish(int pointer, {required bool cancelled}) {
    final ring = _activeRing;
    final start = _startPosition;
    final wasTap = !cancelled && !_didMove;
    _activePointer = null;
    _activeRing = null;
    _startPosition = null;
    _didMove = false;
    if (ring != null && wasTap && start != null) {
      onTap?.call(ring, start);
    } else if (ring != null) {
      if (cancelled) {
        onCancel?.call(ring);
      } else {
        onEnd?.call(ring);
      }
    }
    stopTrackingPointer(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'wheelRingDrag';
}

class _WheelCenter extends StatelessWidget {
  const _WheelCenter({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final data = state.data;
    final rows = data.forms
        .where(
          (form) =>
              form.verb == state.selectedVerb &&
              form.tense == state.selectedTense,
        )
        .toList();
    final noun = data.isNoun ? data.nouns[state.selectedVerb] : null;
    return Material(
      color: Theme.of(context).colorScheme.surface.withValues(alpha: .94),
      shape: const CircleBorder(),
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: 220,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  state.itemLabel,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                Text(
                  data.tenses[state.selectedTense],
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                if (noun != null)
                  Text(
                    '${noun.meaning} · ${noun.gender}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                const Divider(height: 8),
                ...rows.map((form) => _FormRow(state: state, form: form)),
                const SizedBox(height: 2),
                Text(
                  rows.any((form) => state.revealed.contains(form.person))
                      ? 'Antippen zum Verdecken'
                      : 'Zeile antippen = aufdecken',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FormRow extends StatelessWidget {
  const _FormRow({required this.state, required this.form});

  final AppState state;
  final VerbForm form;

  @override
  Widget build(BuildContext context) {
    final revealed = state.revealed.contains(form.person);
    final color = state.rightForm == form
        ? Theme.of(context).colorScheme.tertiaryContainer
        : state.selectedPerson == form.person
        ? Theme.of(context).colorScheme.primaryContainer
        : Colors.transparent;
    return Semantics(
      button: true,
      label:
          '${state.data.persons[form.person]}, '
          '${revealed ? form.form : 'verdeckt'}',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => state.toggleReveal(form.person),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 58,
                child: Text(
                  state.data.persons[form.person],
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: revealed
                    ? LatinFormText(
                        form: form,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontFamily: 'serif',
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    : Text(
                        '••••••',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
              ),
              if (state.rightForm == form)
                const Padding(
                  padding: EdgeInsets.only(left: 2),
                  child: Icon(Icons.check, size: 14),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class LatinFormText extends StatelessWidget {
  const LatinFormText({
    super.key,
    required this.form,
    this.style,
    this.textAlign = TextAlign.center,
  });

  final VerbForm form;
  final TextStyle? style;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Text.rich(
      TextSpan(
        children: form.segments.map((segment) {
          final color = switch (segment.kind) {
            'B' => colors.tertiary,
            'T' => colors.primary,
            'E' => colors.error,
            'P' => colors.secondary,
            'H' => colors.onSurfaceVariant,
            _ => colors.onSurface,
          };
          return TextSpan(
            text: segment.text,
            style: TextStyle(color: color),
          );
        }).toList(),
      ),
      textAlign: textAlign,
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class WheelPainter extends CustomPainter {
  const WheelPainter({
    required this.data,
    required this.selectedVerb,
    required this.selectedTense,
    required this.rotationA,
    required this.rotationB,
    required this.colors,
    required this.textScale,
  });

  final GameData data;
  final int selectedVerb;
  final int selectedTense;
  final double rotationA;
  final double rotationB;
  final Map<String, String> colors;
  final double textScale;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final unit = size.width / 200;
    final paper = _color('paper', const Color(0xFFF6EFE1));
    final rim = _color('rim', const Color(0xFFC9B386));
    final a = _color('present', const Color(0xFFD9E4CC));
    final b = _color('perfect', const Color(0xFFEFD3C9));
    _ring(canvas, center, 78 * unit, 99 * unit, paper);
    _ring(canvas, center, 57 * unit, 78 * unit, paper);
    canvas.drawCircle(center, 99 * unit, Paint()..color = rim);
    canvas.drawCircle(center, 56.4 * unit, Paint()..color = rim);
    canvas.drawCircle(center, 55.8 * unit, Paint()..color = paper);

    final outerStep = 360 / data.tenses.length;
    for (var index = 0; index < data.tenses.length; index++) {
      final selected = _mod(index - selectedTense, data.tenses.length);
      final start = index * outerStep + rotationA - outerStep / 2;
      final fill = data.isDeclension || index < 3 ? a : b;
      _sector(canvas, center, 78 * unit, 99 * unit, start, outerStep, fill);
      final angle = index * outerStep + rotationA;
      _drawLabel(
        canvas,
        center,
        data.tenses[index],
        88.5 * unit,
        angle,
        size: (data.tenses[index].length > 12 ? 7 : 8) * textScale,
        maxWidth: _labelMaxWidth(88.5 * unit, outerStep),
        color: selected == 0
            ? _color('presentInk', const Color(0xFF3D5A35))
            : _ink,
        bold: selected == 0,
      );
    }

    final step = 360 / data.verbs.length;
    for (var index = 0; index < data.verbs.length; index++) {
      final angle = index * step + rotationB;
      final start = angle - step / 2;
      final color = index.isEven
          ? _color('ringEven', const Color(0xFFF1E4C3))
          : _color('ringOdd', const Color(0xFFECDCB5));
      _sector(canvas, center, 57 * unit, 78 * unit, start, step, color);
      final label = data.isNoun
          ? data.nouns[index].nominative
          : data.verbs[index].split(' ').first;
      final meaning = data.isNoun
          ? data.nouns[index].meaning
          : data.verbs[index].split('(').last.replaceAll(')', '');
      _drawLabel(
        canvas,
        center,
        label,
        70.0 * unit,
        angle,
        size: (label.length > 10 ? 5.4 : 7) * textScale,
        maxWidth: _labelMaxWidth(70.0 * unit, step),
        color: _color('ringText', const Color(0xFF3B2E22)),
        bold: index == selectedVerb,
      );
      _drawLabel(
        canvas,
        center,
        meaning,
        64.5 * unit,
        angle,
        size: (meaning.length > 16 ? 3.2 : 4.1) * textScale,
        maxWidth: _labelMaxWidth(64.5 * unit, step),
        color: _color('ringSub', const Color(0xFF7A6040)),
      );
    }

    final pointer = Path()
      ..moveTo(center.dx, center.dy - 56 * unit)
      ..lineTo(center.dx - 5 * unit, center.dy - 64 * unit)
      ..lineTo(center.dx + 5 * unit, center.dy - 64 * unit)
      ..close();
    canvas.drawPath(pointer, Paint()..color = _color('inner', _ink));
  }

  void _ring(
    Canvas canvas,
    Offset center,
    double inner,
    double outer,
    Color color,
  ) {
    canvas.drawCircle(center, outer, Paint()..color = color);
    canvas.drawCircle(center, inner, Paint()..color = _color('paper', color));
  }

  void _sector(
    Canvas canvas,
    Offset center,
    double inner,
    double outer,
    double startDegrees,
    double sweepDegrees,
    Color color,
  ) {
    final path = Path()
      ..arcTo(
        Rect.fromCircle(center: center, radius: outer),
        _radians(startDegrees - 90),
        _radians(sweepDegrees),
        false,
      )
      ..arcTo(
        Rect.fromCircle(center: center, radius: inner),
        _radians(startDegrees + sweepDegrees - 90),
        -_radians(sweepDegrees),
        false,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..color = _color('paper', const Color(0xFFF6EFE1))
        ..style = PaintingStyle.stroke
        ..strokeWidth = .7,
    );
  }

  void _drawLabel(
    Canvas canvas,
    Offset center,
    String text,
    double radius,
    double angle, {
    required double size,
    required double maxWidth,
    required Color color,
    bool bold = false,
  }) {
    final radians = _radians(angle);
    final point = Offset(
      center.dx + radius * math.sin(radians),
      center.dy - radius * math.cos(radians),
    );
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: size.clamp(5, 14),
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    var rotation = radians;
    if (angle % 360 > 90 && angle % 360 < 270) rotation += math.pi;
    canvas
      ..save()
      ..translate(point.dx, point.dy)
      ..rotate(rotation);
    textPainter.paint(
      canvas,
      Offset(-textPainter.width / 2, -textPainter.height / 2),
    );
    canvas.restore();
  }

  double _labelMaxWidth(double radius, double sectorDegrees) =>
      2 * radius * math.sin(_radians(sectorDegrees / 2)) * .88;

  Color _color(String key, Color fallback) {
    final value = colors[key];
    if (value == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) {
      return fallback;
    }
    return Color(int.parse(value.substring(1), radix: 16) | 0xFF000000);
  }

  static const _ink = Color(0xFF3B2E22);

  static int _mod(int number, int modulus) =>
      (number % modulus + modulus) % modulus;

  static double _radians(double degrees) => degrees * math.pi / 180;

  @override
  bool shouldRepaint(covariant WheelPainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.selectedVerb != selectedVerb ||
      oldDelegate.selectedTense != selectedTense ||
      oldDelegate.rotationA != rotationA ||
      oldDelegate.rotationB != rotationB ||
      oldDelegate.colors != colors;
}

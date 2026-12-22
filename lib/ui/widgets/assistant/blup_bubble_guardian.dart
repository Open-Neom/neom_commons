import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

// Shared by the floating Blup assistant and the SAIA stage in Itzli.
abstract final class _BlupPalette {
  static const accent = Color(0xFF4CE5E2);
  static const warm = Color(0xFFFFB877);
  static const textMuted = Color(0xFF9AC5CE);
  static const border = Color(0xFF438C9E);
}

enum BlupBubblePhase { idle, listening, thinking, speaking, unavailable }

/// The host supplies the current task independently from the voice phase.
enum BlupBubbleActivity {
  neutral,
  exploring,
  connecting,
  messaging,
  guiding,
  success,
  alert,
}

/// Blup's map pin and a little companion bubble. The surrounding assistant
/// control owns the localized label and the actual voice and request state.
class BlupBubbleGuardian extends StatefulWidget {
  const BlupBubbleGuardian({
    super.key,
    required this.phase,
    this.activity = BlupBubbleActivity.neutral,
    this.size = 96,
    this.crystalColor,
    this.mouthOpen,
    this.mouthRound,
  }) : assert(size > 0);

  final BlupBubblePhase phase;
  final BlupBubbleActivity activity;
  final double size;
  final Color? crystalColor;

  /// Normalized speech cues from the host. Without cues use the local rhythm.
  final double? mouthOpen, mouthRound;

  @override
  State<BlupBubbleGuardian> createState() => _BlupBubbleGuardianState();
}

class _BlupBubbleGuardianState extends State<BlupBubbleGuardian>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(vsync: this)
    ..addStatusListener(_onStatus);
  Timer? _rest;
  bool _enabled = false;
  late Paint? _crystal = _makeCrystal(widget.crystalColor);

  static Paint? _makeCrystal(Color? color) {
    if (color == null) return null;
    return Paint()
      ..shader = RadialGradient(
        center: const Alignment(-.4, -.55),
        radius: .85,
        colors: [
          Color.lerp(color, _BubblePainter._glint, .92)!,
          Color.lerp(color, _BubblePainter._glint, .32)!,
          color,
        ],
      ).createShader(const Rect.fromLTRB(-13, -13, 13, 13));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled =
        TickerMode.valuesOf(context).enabled &&
        Visibility.of(context) &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (_enabled == enabled) return;
    _enabled = enabled;
    _start();
  }

  @override
  void didUpdateWidget(BlupBubbleGuardian oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.crystalColor != widget.crystalColor) {
      _crystal = _makeCrystal(widget.crystalColor);
    }
    if (oldWidget.phase != widget.phase ||
        (widget.phase == BlupBubblePhase.idle &&
            oldWidget.activity != widget.activity)) {
      _start();
    }
  }

  void _start() {
    _rest?.cancel();
    _motion.reset();
    if (!_enabled) return;
    _motion.duration = switch (widget.phase) {
      BlupBubblePhase.idle => const Duration(milliseconds: 1600),
      BlupBubblePhase.listening => const Duration(milliseconds: 1900),
      BlupBubblePhase.thinking => const Duration(milliseconds: 2400),
      BlupBubblePhase.speaking => const Duration(milliseconds: 3200),
      BlupBubblePhase.unavailable => const Duration(milliseconds: 600),
    };
    if (widget.phase == BlupBubblePhase.speaking ||
        widget.phase == BlupBubblePhase.thinking) {
      _motion.repeat();
    } else {
      _motion.forward();
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    // No frames between glances or once the unavailable pose settles.
    final delay = switch (widget.phase) {
      BlupBubblePhase.idle => const Duration(seconds: 6),
      BlupBubblePhase.listening => const Duration(milliseconds: 1500),
      _ => null,
    };
    if (delay != null) _rest = Timer(delay, _start);
  }

  @override
  void dispose() {
    _rest?.cancel();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.square(widget.size),
      painter: _BubblePainter(
        widget.phase,
        widget.activity,
        _motion,
        _crystal,
        widget.crystalColor,
        widget.mouthOpen,
        widget.mouthRound,
      ),
    ),
  );
}

class _BubblePainter extends CustomPainter {
  _BubblePainter(
    this.phase,
    this.activity,
    this.motion,
    this.crystal,
    this.crystalColor,
    this.mouthOpen,
    this.mouthRound,
  ) : super(repaint: motion);

  final BlupBubblePhase phase;
  final BlupBubbleActivity activity;
  final Animation<double> motion;
  final Paint? crystal;
  final Color? crystalColor;
  final double? mouthOpen, mouthRound;

  static const _ink = Color(0xFF093345);
  static const _glint = Color(0xFFF4FFFF);
  static const _tau = 2 * math.pi;
  static final _pin = Path()
    ..moveTo(-39, 0)
    ..cubicTo(-39, -21, -22, -36, 0, -36)
    ..cubicTo(22, -36, 39, -21, 39, 0)
    ..cubicTo(39, 18, 27, 31, 12, 34)
    ..cubicTo(6, 35, 3, 43, 0, 43)
    ..cubicTo(-3, 43, -6, 35, -12, 34)
    ..cubicTo(-27, 31, -39, 18, -39, 0)
    ..close();

  // All shaders use the same local coordinates at every output size.
  static final _aqua = Paint()
    ..shader = const RadialGradient(
      center: Alignment(-.32, -.58),
      radius: .82,
      colors: [
        Color(0xFFE2FFF6),
        Color(0xFF8DF9EA),
        _BlupPalette.accent,
        Color(0xFF16AABC),
        Color(0xFF167E9B),
      ],
      stops: [0, .32, .62, .90, 1],
    ).createShader(const Rect.fromLTRB(-39, -36, 39, 36));
  static final _muted = Paint()
    ..shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFD7EDEE), _BlupPalette.textMuted, _BlupPalette.border],
    ).createShader(const Rect.fromLTRB(-39, -36, 39, 36));
  static final _honey = Paint()
    ..shader = const RadialGradient(
      center: Alignment(-.4, -.55),
      radius: .85,
      colors: [Color(0xFFFFF4C8), _BlupPalette.warm, Color(0xFFEA8D55)],
    ).createShader(const Rect.fromLTRB(-13, -13, 13, 13));

  final _fill = Paint();
  final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Paint _stroke(Color color, double width) => _line
    ..color = color
    ..strokeWidth = width;

  @override
  void paint(Canvas canvas, Size size) {
    final t = motion.value;
    final beat = _tau * t;
    final lift = (1 - math.cos(beat)) / 2;
    final dictationOff = phase == BlupBubblePhase.unavailable;
    final listening = phase == BlupBubblePhase.listening;
    final thinking = phase == BlupBubblePhase.thinking;
    final speaking = phase == BlupBubblePhase.speaking;
    final (open, round) = speaking ? _voice(t) : (0.0, 0.0);
    final tiny = size.shortestSide < 34;
    final idle = phase == BlupBubblePhase.idle;
    final happy = activity == BlupBubbleActivity.success;
    final alert = activity == BlupBubbleActivity.alert;
    final bob = switch (phase) {
      BlupBubblePhase.unavailable => 2 * lift,
      BlupBubblePhase.idle when happy => -5 * math.sin(beat).abs(),
      _ => -3 * lift - 1.2 * open,
    };

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.shortestSide / 100);
    if (tiny) {
      canvas.translate(0, -2);
      canvas.scale(1.06);
    }

    if (!tiny) {
      final ripple = Rect.fromCenter(
        center: const Offset(-1, 45),
        width: 34 - lift * 6,
        height: 6,
      );
      canvas.drawOval(ripple, _stroke(_ink, 3.6));
      canvas.drawOval(
        ripple,
        _stroke(crystalColor ?? _BlupPalette.accent, 1.9),
      );
      if (thinking) {
        for (var i = 0; i < 3; i++) {
          final rise = (1 - math.cos(beat * 2 - i * 1.1)) / 2;
          _pearl(
            canvas,
            Offset(-37 + 13.0 * i, -31 - 4 * i - 4 * rise),
            3 + rise,
          );
        }
      } else {
        _pearl(canvas, Offset(-37, -25 - 3 * lift), 6);
        _pearl(canvas, Offset(8, -42 + 1.8 * math.sin(beat)), 4);
      }
    }

    canvas.save();
    canvas.translate(-1, bob);
    canvas.scale(1 - .024 * open, 1 + .024 * open);
    canvas.drawPath(_pin, _stroke(_ink, 5.5));
    canvas.drawPath(_pin, dictationOff ? _muted : _aqua);
    canvas.drawPath(_pin, _stroke(const Color(0xB8F4FFFF), 1.8));

    // Two curved reflections keep the glass edge visible on dark surfaces.
    canvas.drawArc(
      const Rect.fromLTRB(-32, -29, 32, 29),
      3.66,
      .61,
      false,
      _stroke(_glint, 4.5),
    );
    canvas.drawCircle(const Offset(-8, -28), 2.3, _fill..color = _glint);
    canvas.drawArc(
      const Rect.fromLTRB(-34, -30, 34, 30),
      .36,
      .67,
      false,
      _stroke(const Color(0x9CF2FFFF), 2.6),
    );

    // Both faces follow the task. During speech keep the jaw rhythm independent
    // of changes of direction, and look up at the companion while reasoning.
    final (dx, dy, tilt) = switch (activity) {
      BlupBubbleActivity.neutral => (1.5 * lift, 0.0, 0.0),
      BlupBubbleActivity.exploring => (-4 + 8 * lift, -1.5, -.07),
      BlupBubbleActivity.connecting => (3.0, -3 + 1.8 * math.sin(beat), .07),
      BlupBubbleActivity.messaging => (-2.5 + 5 * lift, 3.0, .06),
      BlupBubbleActivity.guiding => (-2.0, 0.0, -.12),
      BlupBubbleActivity.success => (0.0, -1.0, .10),
      BlupBubbleActivity.alert => (0.0, 1.0, 0.0),
    };
    canvas.rotate(listening ? -.15 - .05 * lift : tilt + .035 * math.sin(beat));
    canvas.translate(
      listening ? -3 : (thinking ? 4 : dx),
      dictationOff ? 4 : (thinking ? -4 : dy),
    );
    // Dictation can be unavailable while the text chat still works.
    final blink = dictationOff ? 0.0 : _blink(t, .69);
    for (final side in const [-1.0, 1.0]) {
      if (!dictationOff && !tiny && !alert) {
        canvas.drawOval(
          Rect.fromCenter(center: Offset(side * 22, 8), width: 11, height: 5),
          _fill..color = const Color(0xFFFFBE93),
        );
      }
      final wink = idle && activity == BlupBubbleActivity.guiding && side > 0;
      if ((idle && happy) || (wink && lift > .80)) {
        _arcEye(canvas, side * 14, -1, 13, 3.5, happy: true);
      } else {
        _eye(canvas, side * 14, blink, listening || alert ? 8.7 : 7.4);
      }
      if (alert && !dictationOff) {
        canvas.drawLine(
          Offset(side * 10, -14),
          Offset(side * 18, -11),
          _stroke(_ink, 2.5),
        );
      }
    }
    if (thinking) {
      canvas.drawCircle(const Offset(4, 13), 3.5, _fill..color = _ink);
    } else if (dictationOff || (idle && alert)) {
      canvas.drawLine(
        const Offset(-4, 9),
        const Offset(4, 9),
        _stroke(_ink, 3),
      );
    } else {
      _smile(canvas, idle && happy ? .8 : open, round);
    }
    canvas.restore();

    if (!tiny && (speaking || listening)) {
      _waves(canvas, listening, speaking ? open : lift);
    }
    _companion(canvas, t, tiny, open);
    canvas.restore();
  }

  double _blink(double t, double at) {
    final distance = ((t - at).abs() / .055).clamp(0.0, 1.0);
    return (1 + math.cos(distance * math.pi)) / 2;
  }

  void _arcEye(
    Canvas canvas,
    double x,
    double y,
    double width,
    double stroke, {
    bool happy = false,
  }) {
    canvas.drawArc(
      Rect.fromCenter(center: Offset(x, y), width: width, height: width * .75),
      (happy ? math.pi : 0) + .48,
      math.pi - .96,
      false,
      _stroke(_ink, stroke),
    );
  }

  void _eye(Canvas canvas, double x, double blink, double height) {
    if (blink > .75) {
      _arcEye(canvas, x, -2, 12, 3.4);
      return;
    }
    canvas.save();
    canvas.translate(x, -1);
    canvas.scale(1, 1 - blink);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 11, height: height * 2),
      _fill..color = _ink,
    );
    canvas.drawCircle(const Offset(-1.5, -3), 2.15, _fill..color = _glint);
    canvas.restore();
  }

  void _pearl(Canvas canvas, Offset at, double radius) {
    canvas.drawCircle(at, radius, _stroke(_ink, 3));
    canvas.drawCircle(at, radius, _fill..color = _BlupPalette.accent);
    canvas.drawCircle(
      at - Offset(radius * .3, radius * .3),
      radius * .39,
      _fill..color = _glint,
    );
  }

  // The little bubble has its own gaze, blink and reaction. It stays in view
  // even while thinking and at icon size. No extra controller or frame loop.
  void _companion(Canvas canvas, double t, bool tiny, double open) {
    final wobble = math.sin(_tau * t * 2);
    final dictationOff = phase == BlupBubblePhase.unavailable;
    final listening = phase == BlupBubblePhase.listening;
    final thinking = phase == BlupBubblePhase.thinking;
    final speaking = phase == BlupBubblePhase.speaking;
    final alert = activity == BlupBubbleActivity.alert;
    final happy = activity == BlupBubbleActivity.success && !dictationOff;
    final (lookX, lookY, tilt) = switch (activity) {
      _ when dictationOff => (0.0, 1.0, .18),
      _ when listening => (-1.0, 0.0, -.33),
      _ when thinking => (-1.6, -1.5, .32),
      BlupBubbleActivity.neutral => (0.0, 0.0, .15),
      BlupBubbleActivity.exploring => (-2 * math.cos(_tau * t), -.8, -.20),
      BlupBubbleActivity.connecting => (1.6, -1.4, .19),
      BlupBubbleActivity.messaging => (1.2 * wobble, 1.9, .13),
      BlupBubbleActivity.guiding => (-1.2, .6, -.22),
      BlupBubbleActivity.success => (0.0, 0.0, .24),
      BlupBubbleActivity.alert => (0.0, .5, 0.0),
    };
    canvas.save();
    canvas.translate(
      (tiny ? 28 : 31) + math.sin(_tau * t),
      (tiny ? -25 : -29) + (dictationOff ? 2 : 1.5 * wobble - 1.5 * open),
    );
    if (tiny) canvas.scale(1.1);
    canvas.rotate(tilt + .08 * wobble);
    canvas.drawCircle(Offset.zero, 13, _stroke(_ink, 4));
    canvas.drawCircle(
      Offset.zero,
      13,
      dictationOff ? _muted : crystal ?? _honey,
    );
    if (!tiny) {
      canvas.drawCircle(
        Offset.zero,
        12.5,
        _stroke(const Color(0xC9FFFFFF), 1.5),
      );
      canvas.drawCircle(const Offset(-5, -8), 2.2, _fill..color = _glint);
    }
    canvas.translate(lookX, lookY);
    final blink = _blink(t, .35);
    final wink =
        activity == BlupBubbleActivity.guiding ||
        (speaking && !alert && _blink(t, .8) > .25);
    final wide =
        listening || alert || activity == BlupBubbleActivity.connecting;
    for (final x in const [-5.0, 5.0]) {
      if (blink > .7) {
        _arcEye(canvas, x, -2, 5, 2.2);
      } else if (!listening && !thinking && (happy || (wink && x > 0))) {
        _arcEye(canvas, x, 0, 5.4, 2.5, happy: true);
      } else if (thinking) {
        canvas.drawLine(
          Offset(x - 1.5, -1),
          Offset(x + 1.5, -1),
          _stroke(_ink, 2.6),
        );
      } else {
        final h = (wide ? 3.5 : 2.6) * (1 - blink);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(x, -1),
            width: wide || tiny ? 4.6 : 3.5,
            height: h * 2,
          ),
          _fill..color = _ink,
        );
        if (wide && !tiny && blink < .25) {
          canvas.drawCircle(Offset(x - .6, -2.2), .9, _fill..color = _glint);
        }
      }
    }
    if (dictationOff || alert) {
      canvas.drawLine(
        const Offset(-2, 4.5),
        const Offset(2, 4.5),
        _stroke(_ink, 2.2),
      );
    } else if (thinking || listening) {
      canvas.drawCircle(
        Offset(thinking ? 2 : 0, 5),
        thinking ? 1.6 : 2.3,
        _fill..color = _ink,
      );
    } else if (speaking || happy) {
      final height = speaking ? 2.2 + 3.6 * open : 5.5;
      canvas.drawOval(
        Rect.fromLTWH(-3.4, 2.4, 6.8, height),
        _fill..color = _ink,
      );
    } else {
      canvas.drawArc(
        const Rect.fromLTRB(-3.5, 1, 3.5, 6),
        .45,
        math.pi - .9,
        false,
        _stroke(_ink, 2.2),
      );
    }
    canvas.restore();
  }

  void _waves(Canvas canvas, bool listening, double pulse) {
    canvas.save();
    if (listening) canvas.scale(-1, 1);
    for (final radius in const [18.0, 24.0]) {
      final arc = Rect.fromCircle(
        center: const Offset(21, 1),
        radius: radius + 2 * pulse,
      );
      canvas.drawArc(arc, -.43, .86, false, _stroke(_ink, 5));
      canvas.drawArc(
        arc,
        -.43,
        .86,
        false,
        _stroke(crystalColor ?? _BlupPalette.warm, 2.8),
      );
    }
    canvas.restore();
  }

  // Stylized speech beats follow the voice phase independently of audio.
  // Each pair gives jaw opening and lip rounding at 100 ms intervals.
  static const _beats = <(double, double)>[
    (.8, .1),
    (.15, .2),
    (.65, .85),
    (.5, 1),
    (0, .4),
    (.6, 0),
    (.2, 0),
    (1, .2),
    (.5, .1),
    (0, 0),
    (0, 0),
    (.4, .8),
    (.9, .9),
    (.1, .4),
    (.7, 0),
    (.3, 0),
    (.8, .2),
    (.4, .8),
    (.1, .9),
    (.6, 1),
    (.9, .4),
    (.2, 0),
    (0, 0),
    (0, 0),
    (.6, .1),
    (.2, .1),
    (.8, .7),
    (.5, .9),
    (.1, .5),
    (.9, .1),
    (.6, 0),
    (0, 0),
  ];

  (double, double) _voice(double t) {
    if (mouthOpen != null || mouthRound != null) {
      return (
        (mouthOpen ?? 0.0).clamp(0.0, 1.0),
        (mouthRound ?? 0.0).clamp(0.0, 1.0),
      );
    }
    final frame = t * _beats.length;
    final index = frame.floor();
    final a = _beats[index % _beats.length];
    final b = _beats[(index + 1) % _beats.length];
    final f = (1 - math.cos((frame - index) * math.pi)) / 2;
    return (a.$1 + (b.$1 - a.$1) * f, a.$2 + (b.$2 - a.$2) * f);
  }

  void _smile(Canvas canvas, double open, double round) {
    final w = 7.5 + 2 * open - 5 * round;
    final top = 4 - (6 + 3 * round) * open;
    final bottom = 4 + 8 * open;
    canvas.translate(0, 9);
    final lips = Path()
      ..moveTo(-w, 0)
      ..cubicTo(-w * .7, top, w * .7, top, w, 0)
      ..cubicTo(w * .7, bottom, -w * .7, bottom, -w, 0)
      ..close();
    canvas.drawPath(lips, _fill..color = _ink);
    canvas.drawPath(lips, _stroke(_ink, 3.4));
    if (open > .48) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(0, bottom * .58),
          width: w * 1.05,
          height: 3.5 * open,
        ),
        _fill..color = _BlupPalette.warm,
      );
    }
  }

  @override
  bool shouldRepaint(_BubblePainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.mouthOpen != mouthOpen ||
      oldDelegate.mouthRound != mouthRound ||
      oldDelegate.crystalColor != crystalColor ||
      oldDelegate.activity != activity ||
      oldDelegate.motion != motion;
}

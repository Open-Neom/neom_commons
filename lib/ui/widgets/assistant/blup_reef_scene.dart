import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'blup_bubble_guardian.dart';

/// A 3D reef of bubbles. Only the relay and its packets repaint with the
/// conversation. Camera movement is manual and never needs device sensors.
class BlupReefScene extends StatefulWidget {
  const BlupReefScene({
    super.key,
    required this.phase,
    required this.activity,
    required this.lightweight,
    this.crystalColor,
    this.showGuardian = true,
    this.cameraX,
    this.mouthOpen,
    this.mouthRound,
  });

  final BlupBubblePhase phase;
  final BlupBubbleActivity activity;
  final bool lightweight;
  final Color? crystalColor;
  final bool showGuardian;
  final double? cameraX, mouthOpen, mouthRound;

  @override
  State<BlupReefScene> createState() => _BlupReefSceneState();
}

class _BlupReefSceneState extends State<BlupReefScene>
    with SingleTickerProviderStateMixin {
  late final _current = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 10),
  )..addListener(_sample);
  final _relayFrame = ValueNotifier<int>(0);
  int _startFrame = 0;
  double _camera = 0;
  bool _animate = false;

  // Keep the route clock at 15 fps, separate from the face. Elapsed time
  // keeps counting across the ten-second water loop. Resume where we paused.
  void _sample() {
    final elapsed = _current.lastElapsedDuration;
    if (elapsed == null) return;
    _relayFrame.value =
        _startFrame +
        elapsed.inMicroseconds * 15 ~/ Duration.microsecondsPerSecond;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animate =
        TickerMode.valuesOf(context).enabled &&
        Visibility.of(context) &&
        !MediaQuery.disableAnimationsOf(context);
    _updateMotion();
  }

  @override
  void didUpdateWidget(BlupReefScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.phase != widget.phase ||
        oldWidget.lightweight != widget.lightweight) {
      _updateMotion();
    }
  }

  void _updateMotion() {
    if (!_animate ||
        widget.lightweight ||
        widget.phase == BlupBubblePhase.idle ||
        widget.phase == BlupBubblePhase.unavailable) {
      _current.stop();
    } else if (!_current.isAnimating) {
      _startFrame = _relayFrame.value;
      _current.repeat();
    }
  }

  @override
  void dispose() {
    _current.dispose();
    _relayFrame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final phaseColor = switch (widget.phase) {
      BlupBubblePhase.listening => const Color(0xFFACFFE5),
      BlupBubblePhase.thinking => const Color(0xFFBECDFF),
      BlupBubblePhase.speaking => const Color(0xFFFFCF8B),
      BlupBubblePhase.unavailable => const Color(0xFF98BDC7),
      _ =>
        widget.activity == BlupBubbleActivity.success
            ? const Color(0xFFFFDC96)
            : const Color(0xFF65F9EC),
    };
    final accent = Color.lerp(
      phaseColor,
      widget.crystalColor ?? phaseColor,
      .65,
    )!;
    return LayoutBuilder(
      builder: (context, box) {
        final offset = (widget.cameraX ?? _camera).clamp(-.65, .65);
        final view = _ReefCamera(box.biggest, _animate ? offset : 0);
        final portrait = box.maxHeight > box.maxWidth * 1.10;
        final side = box.maxWidth > 460 && box.maxWidth > box.maxHeight * 1.45;
        final avatarSize = portrait
            ? math.min(box.maxHeight * .39, box.maxWidth * .68)
            : side
            ? math.min(box.maxHeight * .51, box.maxWidth * .285)
            : box.maxHeight > 245
            ? box.maxHeight * .37
            : math.min(box.maxHeight - 44, box.maxWidth * .54);
        final alignment = side
            ? Alignment(-.59 * box.maxWidth / (box.maxWidth - avatarSize), 0)
            : portrait || box.maxHeight > 245
            ? const Alignment(0, -.41)
            : const Alignment(0, -.65);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: !_animate || widget.cameraX != null
              ? null
              : (drag) => setState(() {
                  _camera = (_camera - 1.7 * drag.delta.dx / box.maxWidth)
                      .clamp(-.65, .65);
                }),
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: CustomPaint(
                    painter: _Reef(view, widget.lightweight, accent),
                  ),
                ),
                RepaintBoundary(
                  child: CustomPaint(
                    painter: _BubbleNetwork(
                      view,
                      widget.lightweight,
                      accent,
                      _relayFrame,
                    ),
                  ),
                ),
                if (widget.showGuardian)
                  Align(
                    alignment: alignment,
                    child: BlupBubbleGuardian(
                      phase: widget.phase,
                      activity: widget.activity,
                      crystalColor: widget.crystalColor,
                      mouthOpen: widget.mouthOpen,
                      mouthRound: widget.mouthRound,
                      size: math.max(1.0, avatarSize),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// A scene point is anchored at (u, v) at rest. Off-axis projection gives
/// near and distant bubbles different parallax without moving the guardian.
class _ReefCamera {
  _ReefCamera(this.viewport, this.x);
  final Size viewport;
  final double x;

  double get unit => viewport.shortestSide;
  bool get wide => viewport.width > 460 && viewport.aspectRatio > 1.45;

  Offset project(double u, double v, double z) {
    final travel = unit * .74 * x;
    return Offset(
      u * viewport.width + travel * (1 - 4 / z),
      v * viewport.height,
    );
  }
}

const _ice = Color(0xFFCEFFF8);
const _pearl = Color(0xFFB8C3FF);
const _glow = Color(0xFF61EBFE);
const _night = Color(0xFF03263E);

/// A translucent sphere with a darker core, refracted lower rim and
/// specular highlights. All symbols are painted, never interactive buttons.
void _bubble(
  Canvas c,
  Offset center,
  double r,
  Color tint, {
  bool message = false,
}) {
  final ball = Rect.fromCircle(center: center, radius: r);
  final p = Paint()
    ..shader = RadialGradient(
      center: const Alignment(-.11, -.15),
      radius: .59,
      colors: [
        _night.withValues(alpha: message ? .86 : .25),
        tint.withValues(alpha: .10),
        tint.withValues(alpha: .46),
        _ice.withValues(alpha: .86),
      ],
      stops: const [0, .57, .88, 1],
    ).createShader(ball);
  c.drawCircle(center, r, p);
  p
    ..style = PaintingStyle.stroke
    ..strokeWidth = (r * .065).clamp(.65, 1.6)
    ..shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [_ice, tint, _pearl, _ice],
    ).createShader(ball);
  c.drawCircle(center, r, p);
  p
    ..shader = null
    ..strokeCap = StrokeCap.round
    ..color = Colors.white.withValues(alpha: .90)
    ..strokeWidth = r * .12;
  c.drawArc(ball.deflate(r * .20), 3.67, .67, false, p);
  p
    ..color = _pearl
    ..strokeWidth = r * .07;
  c.drawArc(ball.deflate(r * .16), .32, .80, false, p);
  p
    ..style = PaintingStyle.fill
    ..color = _ice;
  c.drawCircle(center + Offset(-.11 * r, -.8 * r), .066 * r, p);
  if (!message) return;
  // Frosted speech balloon with three cut-out dots.
  c.save();
  c.translate(center.dx, center.dy);
  c.scale(r);
  final chat = Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-.54, -.39, .54, .30),
        const Radius.circular(.27),
      ),
    )
    ..moveTo(-.22, .26)
    ..lineTo(-.28, .49)
    ..lineTo(.08, .26)
    ..close();
  c.drawPath(chat, p);
  p.color = _night;
  for (final x in const [-.27, 0.0, .27]) {
    c.drawCircle(Offset(x, -.04), .072, p);
  }
  c.restore();
}

void _halo(Canvas c, Offset center, double radius, Color color) {
  c.drawCircle(
    center,
    radius,
    Paint()
      ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: center, radius: radius)),
  );
}

/// The distant mesh and caustics are cached separately from the packets.
class _Reef extends CustomPainter {
  _Reef(this.camera, this.light, this.accent);
  final _ReefCamera camera;
  final bool light;
  final Color accent;

  @override
  void paint(Canvas c, Size size) {
    if (size.isEmpty) return;
    final area = Offset.zero & size;
    final w = size.width, h = size.height;
    final u = camera.unit;
    c.drawRect(
      area,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF063953),
            Color(0xFF08627B),
            Color(0xFF073751),
            Color(0xFF051831),
            Color(0xFF031023),
          ],
          stops: [0, .18, .44, .66, 1],
        ).createShader(area),
    );
    _halo(c, camera.project(.37, -.1, 7), u * 1.04, const Color(0xA345F8E3));
    _halo(c, camera.project(.96, .51, 6), u * .77, const Color(0x574D5DFA));
    _halo(c, camera.project(.02, .67, 8), u * .7, const Color(0x6011AECE));
    // Soft shafts above the reef with a single light source.
    final beam = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x1CE1FFFC), Color(0x00C5FFFF)],
      ).createShader(Rect.fromLTWH(0, 0, w, h * .58));
    for (final (x, span) in const [
      (.34, .035),
      (.42, .082),
      (.55, .013),
      (.63, .04),
    ]) {
      final top = camera.project(x, 0, 8);
      c.drawPath(
        Path()
          ..moveTo(top.dx, 0)
          ..relativeLineTo(w * span, 0)
          ..lineTo(w * (x * 2 - .92 + span * 3), h * .6)
          ..lineTo(w * (x * 2 - .92), h * .6)
          ..close(),
        beam,
      );
    }
    final random = math.Random(92);
    final p = Paint();
    for (var i = 0; i < (light ? 35 : 108); ++i) {
      final z = 2 + random.nextDouble() * 11;
      final at = camera.project(
        random.nextDouble() * 1.4 - .2,
        random.nextDouble(),
        z,
      );
      final color = i % 4 == 0 ? _pearl : _ice;
      c.drawCircle(
        at,
        (u * .013 / z).clamp(.42, 1.7),
        p..color = color.withValues(alpha: .13 + random.nextDouble() * .46),
      );
    }
    for (final sign in const [-1, 1]) {
      final row = <Offset>[];
      for (var i = 0; i < (light ? 8 : 17); i++) {
        final z = 6 + random.nextDouble() * 6;
        final at = camera.project(
          .5 + sign * (.21 + random.nextDouble() * .44),
          (.01 + i * .051),
          z,
        );
        for (final other in row.reversed.take(2)) {
          c.drawLine(
            other,
            at,
            p
              ..color = const Color(0x335DF3FC)
              ..strokeWidth = .8,
          );
        }
        row.add(at);
        c.drawCircle(at, u * .052 / z, p..color = const Color(0x5657E9F8));
      }
    }
    final focus = camera.wide ? const Offset(.19, .49) : const Offset(.5, .35);
    _halo(
      c,
      Offset(focus.dx * w, focus.dy * h),
      u * .5,
      accent.withValues(alpha: .21),
    );
    if (light) return;
    for (final (x, y, z, r) in const [
      (-.065, .26, 2.8, .125),
      (1.065, .49, 2.6, .12),
      (.81, .055, 7.3, .024),
      (.09, .662, 6.8, .03),
      (.77, .61, 7.1, .038),
      (.31, .09, 6.6, .015),
      (.15, .08, 5.0, .026),
      (.96, .12, 6.8, .012),
      (.75, .74, 5.2, .032),
    ]) {
      _bubble(c, camera.project(x, y, z), r * u, _glow);
    }
  }

  @override
  bool shouldRepaint(_Reef old) =>
      old.camera.x != camera.x || old.accent != accent || old.light != light;
}

enum _Parcel { bus, place, community, notice, privateMessage }

/// An illustrated relay. These symbols are independent of real routes,
/// network traffic, contacts and delivery state.
class _BubbleNetwork extends CustomPainter {
  _BubbleNetwork(this.camera, this.light, this.accent, this.frame)
    : super(repaint: frame);
  final _ReefCamera camera;
  final bool light;
  final Color accent;
  final ValueNotifier<int> frame;

  // Each relay has a screen anchor, depth, and a message marker. Route
  // segments follow the perimeter, leaving the face and karaoke unobstructed.
  static const _portrait = [
    (.128, .211, 3.68, true),
    (.38, .151, 4.35, false),
    (.70, .171, 4.16, false),
    (.913, .269, 3.90, false),
    (.898, .447, 3.72, true),
    (.655, .539, 4.31, false),
    (.334, .542, 4.12, false),
    (.097, .447, 3.94, false),
    (.065, .312, 4.46, false),
  ];
  static const _wide = [
    (.04, .269, 4.17, false),
    (.183, .192, 4.23, false),
    (.34, .235, 4.1, false),
    (.41, .398, 3.91, true),
    (.365, .671, 4.12, false),
    (.219, .79, 4.08, false),
    (.06, .721, 3.92, false),
    (.029, .48, 4.3, true),
  ];

  static Offset _point(Offset a, Offset b, Offset control, double t) =>
      a * ((1 - t) * (1 - t)) + control * (2 * (1 - t) * t) + b * (t * t);

  // Generate one timetable, never roll the dice during a paint. Each lock
  // spends one hop on screen, then 7–12 other parcels travel before the next.
  // The final lock also separates the end from the beginning of the sequence.
  static final _timetable = _makeTimetable();

  static List<_Parcel> _makeTimetable() {
    final random = math.Random();
    const local = [_Parcel.place, _Parcel.notice, _Parcel.community];
    final trips = <_Parcel>[];
    var next = 0;
    for (var cycle = 0; cycle < 11; cycle++) {
      final count = 7 + random.nextInt(6);
      for (var i = 0; i < count; i++) {
        trips.add(local[next++ % local.length]);
      }
      trips.add(_Parcel.privateMessage);
    }
    return trips;
  }

  // A city bus in profile. The windows, stop stripe, lamps and tyres stay
  // upright even on the vertical stretches of the network.
  static void _bus(Canvas c, Paint p) {
    const body = Color(0xFFFFC64E);
    const glass = Color(0xFF13516A);
    void panel(double x, double y, double w, double h, double r, Color color) {
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
        p..color = color,
      );
    }

    panel(-.46, -.51, .58, .13, .06, _ice);
    panel(-.77, -.43, 1.54, .81, .15, body);
    panel(-.74, -.42, 1.47, .08, .04, const Color(0xFFFFF2BA));
    panel(-.76, .12, 1.52, .09, .03, const Color(0xFFE86835));
    for (final x in const [-.67, -.39, -.11]) {
      panel(x, -.29, .22, .32, .04, glass);
      panel(x + .025, -.26, .17, .10, .02, const Color(0xFF7FE4EB));
    }
    panel(.18, -.29, .235, .61, .04, _night);
    panel(.22, -.245, .155, .33, .025, glass);
    panel(.49, -.29, .27, .34, .045, glass);
    panel(.54, -.25, .21, .10, .025, _ice);
    panel(.62, .16, .18, .115, .05, Colors.white);
    panel(-.79, .10, .11, .16, .03, const Color(0xFFFF675F));
    for (final x in const [-.48, .49]) {
      final tire = Offset(x, .36);
      c.drawCircle(tire, .174, p..color = _night);
      c.drawCircle(tire, .105, p..color = _ice);
      c.drawCircle(tire, .047, p..color = glass);
    }
  }

  static final _pin = Path()
    ..moveTo(0, .64)
    ..cubicTo(-.07, .54, -.46, .22, -.46, -.12)
    ..arcToPoint(const Offset(.46, -.12), radius: const Radius.circular(.46))
    ..cubicTo(.46, .22, .07, .54, 0, .64)
    ..close();

  static final _horn = Path()
    ..moveTo(-.56, -.23)
    ..lineTo(-.22, -.23)
    ..lineTo(.31, -.51)
    ..lineTo(.31, .30)
    ..lineTo(-.22, .055)
    ..lineTo(-.56, .055)
    ..close();

  void _parcel(Canvas c, _Parcel kind, Offset at, double r, bool west) {
    final color = switch (kind) {
      _Parcel.bus => _glow,
      _Parcel.place => const Color(0xFFFF9187),
      _Parcel.notice => const Color(0xFFFFC498),
      _Parcel.community => const Color(0xFF92FBCD),
      _Parcel.privateMessage => const Color(0xFFFFCF7C),
    };
    _halo(c, at, r * 1.8, color.withValues(alpha: .39));
    final p = Paint()..color = _night;
    c.drawCircle(at, r * .99, p);
    _bubble(c, at, r, color);
    c.save();
    c.translate(at.dx, at.dy);
    c.scale(r);
    p
      ..color = color
      ..strokeCap = StrokeCap.round;
    switch (kind) {
      case _Parcel.bus:
        if (west) c.scale(-1, 1);
        _bus(c, p);
      case _Parcel.place:
        c.drawPath(_pin, p);
        c.drawCircle(const Offset(0, -.135), .19, p..color = _night);
      case _Parcel.community:
        for (final x in const [-.32, .32, 0.0]) {
          p.color = x == 0 ? _ice : color;
          c.drawCircle(Offset(x, x == 0 ? -.26 : -.10), .18, p);
          c.drawCircle(Offset(x, x == 0 ? .22 : .32), .24, p);
        }
      case _Parcel.notice:
        c.drawLine(
          const Offset(-.32, .04),
          const Offset(-.18, .44),
          p..strokeWidth = .18,
        );
        c.drawPath(_horn, p..color = _ice);
        c.drawArc(
          const Rect.fromLTRB(.02, -.42, .6, .23),
          -.79,
          1.58,
          false,
          p
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = .1,
        );
      case _Parcel.privateMessage:
        c.drawArc(
          const Rect.fromLTRB(-.29, -.56, .29, .10),
          math.pi,
          math.pi,
          false,
          p
            ..strokeWidth = .15
            ..style = PaintingStyle.stroke,
        );
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(-.49, -.21, .49, .51),
            const Radius.circular(.12),
          ),
          p..style = PaintingStyle.fill,
        );
        c.drawCircle(const Offset(0, .08), .11, p..color = _night);
        c.drawLine(
          const Offset(0, .08),
          const Offset(0, .30),
          p..strokeWidth = .10,
        );
    }
    c.restore();
  }

  @override
  void paint(Canvas c, Size size) {
    if (size.isEmpty) return;
    final u = camera.unit;
    final route = camera.wide ? _wide : _portrait;
    final compact = !camera.wide && size.aspectRatio > .74;
    final scale = math.min(1.26, u / 380);
    final time = (frame.value % 150) / 150;
    final period = time * math.pi * 2;
    final points = <Offset>[], radii = <double>[], bends = <Offset>[];
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < route.length; i++) {
      final (x, y, z, message) = route[i];
      final float = light ? 0.0 : math.sin(period + i * 2.1);
      final breathing = light ? 0.0 : .07 * math.cos(period + i * .75);
      final depth = z + breathing;
      final center = camera.project(
        x + (compact ? 0 : .007 * float),
        (compact ? y * 1.34 : y) + .008 * float,
        depth,
      );
      points.add(center);
      radii.add((message ? 18.5 : 9.5) * scale * 4 / depth);
    }
    final bridge = Color.lerp(_glow, accent, .52)!;
    // Secondary peers sit deeper than the main circuit. Their routes split
    // and reconnect, carrying a small pulse in the opposite direction.
    final peers = camera.wide
        ? const [(.045, .60, 5.1, 6), (.33, .51, 5.9, 3), (.37, .15, 5.3, 2)]
        : const [
            (.047, .126, 5.1, 0),
            (.91, .149, 5.8, 2),
            (.952, .546, 5.2, 4),
            (.079, .552, 5.7, 6),
          ];
    for (final (x, y, z, i) in peers) {
      final neighbor = camera.project(x, (compact ? y * 1.34 : y), z);
      final a = points[i], b = points[(i + 1) % points.length];
      paint
        ..strokeWidth = scale
        ..color = bridge.withValues(alpha: .45);
      c.drawLine(a, neighbor, paint);
      c.drawLine(b, neighbor, paint);
      if (!light) {
        final step = (time * 4 + .64 * i) % 2;
        final pulse = step < 1
            ? Offset.lerp(b, neighbor, step)!
            : Offset.lerp(neighbor, a, step - 1)!;
        c.drawCircle(pulse, 2.1 * scale, paint..color = _ice);
      }
      _bubble(c, neighbor, scale * 50 / z, _pearl);
    }
    for (var i = 0; i < points.length; i++) {
      final a = points[i], b = points[(i + 1) % points.length];
      final delta = b - a;
      final control = (a + b) * .5 + Offset(delta.dy, -delta.dx) * .105;
      bends.add(control);
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo(control.dx, control.dy, b.dx, b.dy);
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5 * scale
        ..color = bridge.withValues(alpha: .12);
      c.drawPath(path, paint);
      c.drawPath(
        path,
        paint
          ..strokeWidth = 1.25 * scale
          ..color = bridge.withValues(alpha: .67),
      );
      if (light) continue;
      for (var j = 0; j < 4; j++) {
        final t = ((time * 2 + j) / 4) % 1;
        c.drawCircle(
          _point(a, b, control, t),
          scale * 1.36,
          paint
            ..style = PaintingStyle.fill
            ..color = _ice.withValues(alpha: .76),
        );
      }
    }
    for (var i = 0; i < points.length; i++) {
      final message = route[i].$4;
      final color = i % 3 == 1 ? _pearl : bridge;
      if (message) {
        _halo(c, points[i], radii[i] * 1.82, color.withValues(alpha: .28));
      }
      _bubble(c, points[i], radii[i], color, message: message);
    }
    // A bus and one local story, on opposite sides of the circuit. Change
    // the story only as it enters a relay, when the travelling bubble closes.
    for (final transit in const [true, false]) {
      final hop = (light ? 0.0 : frame.value / 30) + (transit ? .47 : .67);
      final stop = hop.floor();
      final i = (stop + (transit ? 1 : 5)) % points.length;
      final j = (i + 1) % points.length;
      final a = points[i], b = points[j];
      final step = hop - stop;
      final kind = transit ? _Parcel.bus : _timetable[stop % _timetable.length];
      final depth = route[i].$3 * (1 - step) + route[j].$3 * step;
      final radius = (transit ? 20.0 : 15.5) * scale * 4 / depth;
      final t = step + .26 * math.sin(step * 2 * math.pi) / (2 * math.pi);
      if (step < .21 && !light) {
        c.drawCircle(
          a,
          radii[i] + step * radius * 4,
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.7 * scale
            ..color = _ice.withValues(
              alpha: .82 * (1 - step / .21).clamp(0.0, 1.0),
            ),
        );
      }
      final k = Curves.easeOut.transform(
        (math.min(t, 1 - t) * (b - a).distance / (radius * 1.25)).clamp(
          0.0,
          1.0,
        ),
      );
      if (k < .03) continue;
      for (var n = 1; n <= 3; n++) {
        final trail = t - n * .047;
        if (trail <= 0) continue;
        c.drawCircle(
          _point(a, b, bends[i], trail),
          k * (4 - n) * scale * .82,
          paint
            ..style = PaintingStyle.fill
            ..color = const Color(0xEAFFEAB6),
        );
      }
      _parcel(
        c,
        kind,
        _point(a, b, bends[i], t),
        k * radius,
        route[j].$1 < route[i].$1,
      );
    }
    if (light) return;
    for (var i = 0; i < 15; i++) {
      final rise = (i * .618 + time) % 1;
      final x =
          (i.isEven ? .08 : .92) + .079 * math.sin(rise * math.pi * 2 + i * 2);
      final at = camera.project(x, .83 - rise * .86, 2.5 + (i % 7));
      final r =
          scale * (1.2 + i % 4) * math.min(1.0, math.min(rise, 1 - rise) * 10);
      c.drawCircle(
        at,
        r,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7
          ..color = const Color(0x8CC5FCFF),
      );
      c.drawCircle(
        at - Offset(.34 * r, .44 * r),
        r * .21,
        paint
          ..style = PaintingStyle.fill
          ..color = _ice,
      );
    }
  }

  @override
  bool shouldRepaint(_BubbleNetwork old) =>
      old.camera.x != camera.x ||
      old.light != light ||
      old.accent != accent ||
      old.frame != frame;
}

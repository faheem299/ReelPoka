import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Opening animation. Android shows the Reelpoka mascot on black while the app
/// starts; this screen takes over with the mascot in the same place and pose,
/// brings it to life, then hands over to the app.
///
/// The mascot is drawn in code from the shapes in assets/logo/reelpoka-icon.svg
/// (a 512 x 512 design), so each part can move on its own.

const introDuration = Duration(milliseconds: 1700);

/// Same black as the Android launch screen (res/values/colors.xml).
const introBackground = Color(0xFF000000);

/// On-screen size of the logo's 512-unit square. Matches the logo on
/// Android 12+'s launch screen so the handoff doesn't jump. If it does on a
/// device, this is the number to tune.
const splashLogoSize = 192.0;

const _white = Color(0xFFF8F2FF);
const _pink = Color(0xFFFF4F8B);
const _ink = Color(0xFF1A0B2E);

/// Where every moving part is at one moment. t=0 and t=1 are the logo's own
/// pose, so the start matches the launch screen and the end has no snap.
class MascotPose {
  final double hop; // vertical offset in logo units; negative = up
  final double squash; // >0 squashed flat, <0 stretched tall
  final double leftAntenna; // rotation in radians
  final double rightAntenna;
  final double eyeOpen; // 1 = open, 0 = shut
  final double cheekAlpha;
  const MascotPose({
    required this.hop,
    required this.squash,
    required this.leftAntenna,
    required this.rightAntenna,
    required this.eyeOpen,
    required this.cheekAlpha,
  });
}

/// Progress 0..1 through [start, end], or null outside it.
double? _phase(double t, double start, double end) =>
    t < start || t > end ? null : (t - start) / (end - start);

/// 0 -> 1 -> 0 over [start, end], zero outside.
double _bump(double t, double start, double end) {
  final p = _phase(t, start, end);
  return p == null ? 0 : math.sin(math.pi * p);
}

/// Springy wiggle that dies out by the end of [start, end].
double _wiggle(double t, double start, double end) {
  final p = _phase(t, start, end);
  if (p == null) return 0;
  return 0.30 * math.sin(2 * math.pi * 3 * p) * math.pow(1 - p, 1.5);
}

MascotPose mascotPoseAt(double t) {
  // Timeline: hold the logo pose, crouch, hop, land, wiggle, blink.
  final jump = _phase(t, 0.18, 0.42);
  final hop = jump == null ? 0.0 : -48 * 4 * jump * (1 - jump);
  final squash = 0.12 * _bump(t, 0.08, 0.18) // crouch before take-off
      -
      0.06 * _bump(t, 0.18, 0.42) // stretch in the air
      +
      0.09 * _bump(t, 0.42, 0.56); // land
  return MascotPose(
    hop: hop,
    squash: squash,
    leftAntenna: _wiggle(t, 0.20, 0.90),
    rightAntenna: -_wiggle(t, 0.24, 0.94),
    eyeOpen: 1 - 0.92 * _bump(t, 0.62, 0.72),
    cheekAlpha: 0.75 + 0.2 * _bump(t, 0.62, 0.82),
  );
}

class IntroScreen extends StatefulWidget {
  final VoidCallback onDone;
  const IntroScreen({super.key, required this.onDone});

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: introDuration)
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed) _finish();
        });
  bool _started = false;
  bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      // The phone asks for no animations: go straight to the app.
      WidgetsBinding.instance.addPostFrameCallback((_) => _finish());
    } else {
      _c.forward();
    }
  }

  void _finish() {
    if (_done || !mounted) return;
    _done = true;
    widget.onDone();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final word = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.40, 0.70, curve: Curves.easeOutCubic),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: introBackground,
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _finish, // tap anywhere to skip
        // Material, not a plain box: text needs it for its default style.
        child: Material(
          color: introBackground,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: CustomPaint(
                  size: const Size.square(splashLogoSize),
                  painter: MascotPainter(_c),
                ),
              ),
              // App name, sliding up under the mascot. Transform keeps the
              // mascot exactly centred, where the launch screen put it.
              Center(
                child: AnimatedBuilder(
                  animation: word,
                  builder: (_, child) => Transform.translate(
                    offset: Offset(
                        0, splashLogoSize * 0.5 + (1 - word.value) * 20),
                    child: Opacity(opacity: word.value, child: child),
                  ),
                  child: const Text(
                    'Reelpoka',
                    style: TextStyle(
                      fontFamily: 'Montserrat',
                      fontWeight: FontWeight.w800,
                      fontSize: 34,
                      letterSpacing: 1.2,
                      color: _white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Draws the mascot in the 512-unit space of the logo, posed by [progress].
class MascotPainter extends CustomPainter {
  final Animation<double> progress;
  MascotPainter(this.progress) : super(repaint: progress);

  // Bottom centre of the body: the hop and squash pivot here, like feet.
  static const _feet = Offset(286, 396);

  @override
  void paint(Canvas canvas, Size size) {
    final pose = mascotPoseAt(progress.value);
    canvas.save();
    canvas.scale(size.width / 512);

    canvas.translate(_feet.dx, _feet.dy + pose.hop);
    canvas.scale(1 + pose.squash * 0.8, 1 - pose.squash);
    canvas.translate(-_feet.dx, -_feet.dy);

    _antenna(canvas,
        base: const Offset(222, 178),
        c1: const Offset(210, 136),
        c2: const Offset(180, 110),
        end: const Offset(166, 80),
        tip: const Offset(164, 74),
        angle: pose.leftAntenna);
    _antenna(canvas,
        base: const Offset(276, 204),
        c1: const Offset(286, 162),
        c2: const Offset(304, 130),
        end: const Offset(314, 98),
        tip: const Offset(316, 92),
        angle: pose.rightAntenna);

    // Body: a triangle with a thick round-joined outline = soft play button.
    final body = Path()
      ..moveTo(190, 152)
      ..lineTo(190, 360)
      ..lineTo(382, 256)
      ..close();
    canvas.drawPath(body, Paint()..color = _white);
    canvas.drawPath(
      body,
      Paint()
        ..color = _white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 72
        ..strokeJoin = StrokeJoin.round,
    );

    for (final eye in const [Offset(236, 246), Offset(292, 246)]) {
      canvas.save();
      canvas.translate(eye.dx, eye.dy);
      canvas.scale(1, pose.eyeOpen);
      canvas.drawCircle(Offset.zero, 25, Paint()..color = _ink);
      canvas.drawCircle(
          const Offset(-8, -9), 8, Paint()..color = const Color(0xFFFFFFFF));
      canvas.restore();
    }

    final cheek = Paint()..color = _pink.withValues(alpha: pose.cheekAlpha);
    for (final c in const [Offset(210, 292), Offset(318, 292)]) {
      canvas.drawOval(Rect.fromCenter(center: c, width: 34, height: 20), cheek);
    }

    canvas.drawPath(
      Path()
        ..moveTo(248, 284)
        ..quadraticBezierTo(264, 298, 280, 284),
      Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  void _antenna(
    Canvas canvas, {
    required Offset base,
    required Offset c1,
    required Offset c2,
    required Offset end,
    required Offset tip,
    required double angle,
  }) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(angle);
    canvas.translate(-base.dx, -base.dy);
    canvas.drawPath(
      Path()
        ..moveTo(base.dx, base.dy)
        ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy),
      Paint()
        ..color = _white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(tip, 24, Paint()..color = _pink);
    canvas.drawCircle(tip - const Offset(8, 8), 7,
        Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.7));
    canvas.restore();
  }

  @override
  bool shouldRepaint(MascotPainter old) => old.progress != progress;
}

import 'dart:math' as math;
import 'package:flutter/material.dart';

/// The same warm amber family as Cue Wave. A deeper amber is used on light
/// surfaces so the small Pro wordmark remains legible.
const cueWaveAmber = Color(0xffe8ad59);

class CueMapWordmark extends StatelessWidget {
  const CueMapWordmark({super.key, this.style, this.prefix = '',
    this.textAlign, this.maxLines = 1});
  final TextStyle? style;
  final String prefix;
  final TextAlign? textAlign;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Text.rich(
      TextSpan(
        text: '${prefix}CueMap ',
        children: [
          TextSpan(text: 'Pro', style: TextStyle(
            color: dark ? cueWaveAmber : const Color(0xff9b5417),
            fontWeight: FontWeight.w800,
          )),
        ],
      ),
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// Branded page-level loading state. It is displayed only while actual work
/// is pending, and never imposes a minimum wait on the caller.
class CueMapLoading extends StatelessWidget {
  const CueMapLoading({super.key, this.label = 'Loading your workspace…', this.size = 88});
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Semantics(
          label: label,
          liveRegion: true,
          child: ExcludeSemantics(child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CueWaveLoadingMark(size: size),
              const SizedBox(height: 18),
              CueMapWordmark(
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 7),
              Text(label, style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant),
                textAlign: TextAlign.center),
            ],
          )),
        ),
      ),
    );
  }
}

/// Draws the existing Cue Wave logo as separate components (not a spinning
/// bitmap): the amber C orbits, the charcoal tile and five wave bars stay still.
class CueWaveLoadingMark extends StatefulWidget {
  const CueWaveLoadingMark({super.key, this.size = 88});
  final double size;
  @override
  State<CueWaveLoadingMark> createState() => _CueWaveLoadingMarkState();
}

class _CueWaveLoadingMarkState extends State<CueWaveLoadingMark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rotation = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 1900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _rotation.stop();
      _rotation.value = 0;
    } else if (!_rotation.isAnimating) {
      _rotation.repeat();
    }
  }

  @override
  void dispose() {
    _rotation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? 1.0 : .72, end: 1.0),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 380),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
      child: RepaintBoundary(
        child: CustomPaint(
          key: const ValueKey('cuemap-animated-wave'),
          size: Size.square(widget.size),
          painter: _CueWaveLoadingPainter(_rotation),
        ),
      ),
    );
  }
}

/// The app's one-time opening sequence: the logo arrives, the C makes a
/// complete orbit, the sound-wave bars bounce, then the wordmark settles in.
/// Slow network/auth startup continues with the normal loading mark afterward.
class CueMapOpening extends StatefulWidget {
  const CueMapOpening({super.key, required this.onComplete});
  final VoidCallback onComplete;

  @override
  State<CueMapOpening> createState() => _CueMapOpeningState();
}

class _CueMapOpeningState extends State<CueMapOpening>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 1250),
  )..addStatusListener((status) {
      if (status == AnimationStatus.completed) _complete();
    });
  bool _finished = false;
  bool _started = false;

  void _complete() {
    if (!mounted || _finished) return;
    _finished = true;
    // Avoid updating an ancestor during dependency resolution or painting.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onComplete();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.value = 1;
      _complete();
    } else if (!_started && !_finished) {
      _started = true;
      _motion.forward();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(26),
      child: Semantics(label: 'Opening CueMap Pro', liveRegion: true,
        child: ExcludeSemantics(child: AnimatedBuilder(
          animation: _motion,
          builder: (context, _) {
            final t = _motion.value;
            final arrive = Curves.easeOutBack.transform((t / .38).clamp(0.0, 1.0).toDouble());
            final orbit = Curves.easeInOutCubic.transform(((t - .12) / .68).clamp(0.0, 1.0).toDouble());
            final reveal = Curves.easeOutCubic.transform(((t - .38) / .52).clamp(0.0, 1.0).toDouble());
            return Column(mainAxisSize: MainAxisSize.min, children: [
              Transform.scale(scale: .64 + .36 * arrive,
                child: CustomPaint(
                  key: const ValueKey('cuemap-opening-mark'),
                  size: const Size.square(136),
                  painter: _CueWaveLoadingPainter(
                    AlwaysStoppedAnimation(orbit), pulse: t),
                )),
              const SizedBox(height: 24),
              Opacity(opacity: reveal, child: Transform.translate(
                offset: Offset(0, 14 * (1 - reveal)),
                child: CueMapWordmark(
                  style: theme.textTheme.headlineMedium?.copyWith(fontSize: 34, fontWeight: FontWeight.w800),
                  textAlign: TextAlign.center,
                ),
              )),
            ]);
          },
        )),
      ),
    ));
  }
}

class _CueWaveLoadingPainter extends CustomPainter {
  _CueWaveLoadingPainter(this.rotation, {this.pulse}) : super(repaint: rotation);
  final Animation<double> rotation;
  final double? pulse;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 160, size.height / 160);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 160, 160), const Radius.circular(30)),
      Paint()..color = const Color(0xff202227),
    );
    final arc = Path()
      ..moveTo(116, 43)
      ..cubicTo(83, 15, 35, 36, 32, 77)
      ..cubicTo(29, 121, 80, 146, 116, 117);
    canvas.save();
    canvas.translate(80, 80);
    canvas.rotate(rotation.value * 2 * math.pi);
    canvas.translate(-80, -80);
    canvas.drawPath(arc, Paint()
      ..color = cueWaveAmber
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round);
    canvas.restore();
    final wavePaint = Paint()..color = cueWaveAmber;
    // The five original logo bars, in the original 160x160 design coordinates.
    final bars = const [
      Rect.fromLTWH(52, 69, 8, 22),
      Rect.fromLTWH(66, 58, 8, 44),
      Rect.fromLTWH(80, 47, 8, 66),
      Rect.fromLTWH(94, 60, 8, 40),
      Rect.fromLTWH(108, 70, 8, 20),
    ];
    for (var i = 0; i < bars.length; i++) {
      final bar = bars[i];
      final t = pulse;
      // The pulse returns to the exact original logo geometry at both ends.
      final scale = t == null ? 1.0
          : 1 + .27 * math.sin(math.pi * t) * math.sin(6 * math.pi * t - i * .85);
      final rect = Rect.fromCenter(center: bar.center, width: bar.width, height: bar.height * scale);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(4)), wavePaint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CueWaveLoadingPainter oldDelegate) =>
      oldDelegate.rotation != rotation || oldDelegate.pulse != pulse;
}

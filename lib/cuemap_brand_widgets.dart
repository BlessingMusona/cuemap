import 'dart:async';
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
  const CueMapLoading({super.key, this.label = 'Loading your workspace…', this.size = 88, this.anchorKey});
  final String label;
  final double size;
  final GlobalKey? anchorKey;

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      label: label,
      liveRegion: true,
      child: ExcludeSemantics(child: SizedBox(key: anchorKey, child: CueWaveLoadingMark(size: size))),
    ),
  );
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

/// Launch sequence: show the completed logo for 1.75 seconds after the first
/// rendered frame; then briefly part the mark, assemble the C and five wave
/// bars, and bring the two halves of the wordmark together again.
class CueMapOpening extends StatefulWidget {
  const CueMapOpening({super.key, required this.onComplete, this.anchorKey});
  final VoidCallback onComplete;
  final GlobalKey? anchorKey;

  @override
  State<CueMapOpening> createState() => _CueMapOpeningState();
}

double _stage(double t, double start, double end) =>
    ((t - start) / (end - start)).clamp(0.0, 1.0).toDouble();

class _CueMapOpeningState extends State<CueMapOpening>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 2250),
  )..addStatusListener((status) {
      if (status == AnimationStatus.completed) _complete();
    });
  bool _finished = false;
  bool _started = false;
  Timer? _holdTimer;

  void _complete() {
    if (!mounted || _finished) return;
    _finished = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onComplete();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _holdTimer?.cancel();
      _motion.stop();
      _motion.value = 1;
      _complete();
    } else if (!_started && !_finished) {
      _started = true;
      // Do not count platform/plugin initialization before the first visible
      // Flutter frame. Hold the complete logo in its resting pose, then start.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _finished) return;
        _holdTimer = Timer(const Duration(milliseconds: 1750), () {
          if (mounted && !_finished) _motion.forward();
        });
      });
    }
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wordStyle = theme.textTheme.headlineMedium?.copyWith(
      fontSize: 34, fontWeight: FontWeight.w800,
    ) ?? const TextStyle(fontSize: 34, fontWeight: FontWeight.w800);
    final proColor = theme.brightness == Brightness.dark
        ? cueWaveAmber : const Color(0xff9b5417);
    return Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(26),
      child: Semantics(label: 'Opening CueMap Pro', liveRegion: true,
        child: ExcludeSemantics(child: AnimatedBuilder(
          animation: _motion,
          builder: (context, _) {
            final clock = _motion.value;
            // The resting pose is the fully assembled mark. Spend the first
            // 350 ms separating the C and wave before the 1.9-second assembly,
            // so starting the animation never jumps to a blank screen.
            const separation = 350 / 2250;
            final t = clock < separation
                ? 1 - Curves.easeInOutCubic.transform(_stage(clock, 0, separation))
                : _stage(clock, separation, 1);
            final arrive = Curves.easeOutBack.transform(_stage(t, 0, .30));
            final name = Curves.easeOutCubic.transform(_stage(t, .54, .86));
            return Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(key: widget.anchorKey, child: Transform.scale(
                scale: .90 + .10 * arrive,
                child: CustomPaint(
                  key: const ValueKey('cuemap-opening-mark'),
                  size: const Size.square(144),
                  painter: _CueWaveAssemblyPainter(t),
                ),
              )),
              const SizedBox(height: 24),
              Opacity(opacity: name, child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Transform.translate(
                    offset: Offset(-24 * (1 - name), 9 * (1 - name)),
                    child: Text('CueMap ', style: wordStyle),
                  ),
                  Transform.translate(
                    offset: Offset(24 * (1 - name), 9 * (1 - name)),
                    child: Text('Pro', style: wordStyle.copyWith(color: proColor)),
                  ),
                ]),
              )),
            ]);
          },
        )),
      ),
    ));
  }
}

/// Keeps the real app mounted beneath an opaque launch screen. Once startup
/// is ready, the mark expands past the edges of the display while gently
/// crossfading into the real app. The zoom is anchored on the measured logo.
/// If startup is slow, only the rotating logo remains; no artificial timer
/// delays the network/auth path after the intro has completed.
class CueMapLaunchTransition extends StatefulWidget {
  const CueMapLaunchTransition({
    super.key, required this.ready, required this.workspace,
    required this.theme, required this.darkTheme, this.title = 'CueMap Pro',
  });
  final bool ready;
  final Widget workspace;
  final ThemeData theme, darkTheme;
  final String title;

  @override
  State<CueMapLaunchTransition> createState() => _CueMapLaunchTransitionState();
}

class _CueMapLaunchTransitionState extends State<CueMapLaunchTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _reveal = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 850),
  )..addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted && !_revealed) {
        setState(() => _revealed = true);
      }
    });
  bool _openingDone = false;
  bool _useLoader = false;
  bool _revealed = false;
  bool _reduced = false;
  final _viewportKey = GlobalKey();
  final _openingMarkKey = GlobalKey();
  final _loadingMarkKey = GlobalKey();
  Alignment? _zoomAnchor;
  double? _markSide;

  void _captureLogoPosition() {
    final viewport = _viewportKey.currentContext?.findRenderObject();
    final logo = (_useLoader ? _loadingMarkKey : _openingMarkKey)
        .currentContext?.findRenderObject();
    if (viewport is! RenderBox || logo is! RenderBox ||
        !viewport.hasSize || !logo.hasSize) return;
    final viewSize = viewport.size;
    if (viewSize.isEmpty || logo.size.isEmpty) return;
    final center = logo.localToGlobal(logo.size.center(Offset.zero), ancestor: viewport);
    if (!center.dx.isFinite || !center.dy.isFinite) return;
    _zoomAnchor = Alignment(
      (2 * center.dx / viewSize.width - 1).clamp(-1.0, 1.0).toDouble(),
      (2 * center.dy / viewSize.height - 1).clamp(-1.0, 1.0).toDouble(),
    );
    _markSide = math.min(logo.size.width, logo.size.height);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (_reduced && _reveal.isAnimating) {
      _reveal.value = 1;
    }
  }

  @override
  void didUpdateWidget(covariant CueMapLaunchTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ready && !oldWidget.ready) {
      // Read logo render geometry only after this frame has finished layout.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _beginReveal();
      });
    }
  }

  void _openingComplete() {
    if (!mounted || _openingDone) return;
    setState(() {
      _openingDone = true;
      // Keep the finished wordmark visible through the transition when ready.
      _useLoader = !widget.ready;
    });
    _beginReveal();
  }

  void _beginReveal() {
    if (!_openingDone || !widget.ready || _revealed || _reveal.isAnimating) return;
    if (_reduced) {
      _reveal.value = 1;
    } else {
      _captureLogoPosition();
      _reveal.forward();
    }
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final splash = _revealed ? null : MaterialApp(
      title: widget.title,
      debugShowCheckedModeBanner: false,
      theme: widget.theme,
      darkTheme: widget.darkTheme,
      home: Scaffold(body: _useLoader
        ? CueMapLoading(label: 'Opening CueMap Pro…', size: 104, anchorKey: _loadingMarkKey)
        : CueMapOpening(onComplete: _openingComplete, anchorKey: _openingMarkKey)),
    );
    return LayoutBuilder(builder: (context, constraints) => AnimatedBuilder(
      animation: _reveal,
      builder: (context, _) {
        final t = _reveal.value;
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final side = _markSide ?? (_useLoader ? 104.0 : 144.0);
        final anchor = _zoomAnchor ?? Alignment(0, _useLoader || height <= 0
          ? 0 : (-64 / height).clamp(-1.0, 1.0).toDouble());
        final dx = width * (1 + anchor.x.abs()) / 2;
        final dy = height * (1 + anchor.y.abs()) / 2;
        // Cover every corner, even on landscape tablets and ultrawide screens.
        // The logo's inscribed circle is comfortably larger than the viewport.
        final target = math.max(1.0, 2.12 * math.sqrt(dx * dx + dy * dy) / side);
        final zoom = Curves.easeInOutCubic.transform(_stage(t, 0, 1));
        final fade = Curves.easeInOut.transform(_stage(t, .34, 1));
        return Stack(
          key: _viewportKey,
          alignment: Alignment.center,
          fit: StackFit.expand,
          clipBehavior: Clip.hardEdge,
          children: [
            // Keep this position and wrapper structure stable even after the
            // overlay is removed so the workspace Navigator is never reset.
            IgnorePointer(
              ignoring: !_revealed,
              child: ExcludeFocus(
                excluding: !_revealed,
                child: ExcludeSemantics(
                  excluding: !_revealed,
                  child: Transform.scale(
                    scale: 1,
                    child: widget.workspace,
                  ),
                ),
              ),
            ),
            if (splash != null) AbsorbPointer(
              child: ClipRect(child: Opacity(
                opacity: 1 - fade,
                child: Transform.scale(
                  key: const ValueKey('cuemap-fullscreen-zoom'),
                  alignment: anchor,
                  scale: _reduced ? 1 : math.pow(target, zoom).toDouble(),
                  child: splash,
                ),
              )),
            ),
          ],
        );
      },
    ));
  }
}

Path _cueArc() => Path()
  ..moveTo(116, 43)
  ..cubicTo(83, 15, 35, 36, 32, 77)
  ..cubicTo(29, 121, 80, 146, 116, 117);

const _cueBars = [
  Rect.fromLTWH(52, 69, 8, 22),
  Rect.fromLTWH(66, 58, 8, 44),
  Rect.fromLTWH(80, 47, 8, 66),
  Rect.fromLTWH(94, 60, 8, 40),
  Rect.fromLTWH(108, 70, 8, 20),
];

class _CueWaveAssemblyPainter extends CustomPainter {
  const _CueWaveAssemblyPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 160, size.height / 160);
    final tile = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, 160, 160), const Radius.circular(30));
    canvas.drawRRect(tile, Paint()..color = const Color(0xff202227));
    canvas.clipRRect(tile);
    final ink = Paint()..color = cueWaveAmber;
    final join = Curves.easeInOutCubic.transform(_stage(t, .08, .73));
    final trace = Curves.easeInOutCubic.transform(_stage(t, .10, .74));
    final arc = _cueArc();
    canvas.save();
    canvas.translate(80 - 32 * (1 - join), 80);
    canvas.rotate(-.65 * math.pi * (1 - join));
    canvas.translate(-80, -80);
    final partial = Path();
    for (final metric in arc.computeMetrics()) {
      if (trace > 0) {
        partial.addPath(metric.extractPath(0, metric.length * trace), Offset.zero);
      }
    }
    canvas.drawPath(partial, Paint()
      ..color = cueWaveAmber
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round);
    canvas.restore();
    for (var i = 0; i < _cueBars.length; i++) {
      final bar = _cueBars[i];
      final start = .12 + i * .067;
      final grow = Curves.easeOutCubic.transform(_stage(t, start, start + .21));
      if (grow == 0) continue;
      final center = bar.center + Offset(28 * (1 - join), 0);
      final rect = Rect.fromCenter(center: center, width: bar.width,
        height: bar.height * grow);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(4)), ink);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CueWaveAssemblyPainter oldDelegate) =>
      oldDelegate.t != t;
}

class _CueWaveLoadingPainter extends CustomPainter {
  _CueWaveLoadingPainter(this.rotation) : super(repaint: rotation);
  final Animation<double> rotation;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 160, size.height / 160);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 160, 160), const Radius.circular(30)),
      Paint()..color = const Color(0xff202227),
    );
    final arc = _cueArc();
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
    const bars = _cueBars;
    for (var i = 0; i < bars.length; i++) {
      final bar = bars[i];
      final rect = bar;
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(4)), wavePaint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CueWaveLoadingPainter oldDelegate) =>
      oldDelegate.rotation != rotation;
}

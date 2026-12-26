import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../i18n/translations.g.dart';
import '../kit/evolve_button.dart';
import '../kit/evolve_surface.dart';

class TutorialStep {
  const TutorialStep(this.target, this.title, this.description);

  final GlobalKey target;
  final String title;
  final String description;
}

/// A route-level spotlight so controls in the app bar and bottom bar can
/// participate in the same walkthrough as controls inside a page.
class TutorialOverlay extends StatefulWidget {
  const TutorialOverlay({
    super.key,
    required this.section,
    required this.steps,
    required this.lastLabel,
    required this.onFinish,
    required this.onSkip,
    this.onStepChanged,
  });

  final String section;
  final List<TutorialStep> steps;
  final String lastLabel;
  final VoidCallback onFinish;
  final VoidCallback onSkip;
  final ValueChanged<TutorialStep>? onStepChanged;

  @override
  State<TutorialOverlay> createState() => _TutorialOverlayState();
}

class _TutorialOverlayState extends State<TutorialOverlay> {
  final _portal = OverlayPortalController()..show();
  final _copyScroll = ScrollController(keepScrollOffset: false);
  int _index = 0;
  Rect? _target;

  @override
  void dispose() {
    _copyScroll.dispose();
    super.dispose();
  }

  void _move(int index) {
    if (index == widget.steps.length) {
      widget.onFinish();
      return;
    }
    setState(() {
      _index = index;
      _target = null;
    });
    widget.onStepChanged?.call(widget.steps[index]);
  }

  void _measure(BuildContext overlay, GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !overlay.mounted || widget.steps[_index].target != key) {
        return;
      }
      final anchor = key.currentContext;
      final box = anchor?.findRenderObject();
      final layer = overlay.findRenderObject();
      if (anchor == null ||
          box is! RenderBox ||
          !box.hasSize ||
          layer is! RenderBox) {
        return;
      }

      // Tight headers and the statistics page can scroll independently.
      final scroll = Scrollable.maybeOf(anchor, axis: Axis.vertical);
      if (scroll != null && scroll.position.maxScrollExtent > 0) {
        scroll.position.ensureVisible(box, alignment: .5);
      }
      final rect =
          layer.globalToLocal(box.localToGlobal(Offset.zero)) & box.size;
      if (_target != rect) setState(() => _target = rect);
    });
  }

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: _portal,
    overlayChildBuilder: (context) => Positioned.fill(
      child: Material(
        color: Colors.transparent,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final step = widget.steps[_index];
            _measure(context, step.target);
            final size = constraints.biggest;
            // This portal inherits the Scaffold body's reduced padding,
            // but paints across the entire route.
            final view = View.of(context);
            final insets = EdgeInsets.fromViewPadding(
              view.viewPadding,
              view.devicePixelRatio,
            );
            final safe = insets.deflateRect(Offset.zero & size).deflate(14);
            // Full-width controls still need room for the outline.
            final target = _target
                ?.inflate(5)
                .intersect((Offset.zero & size).deflate(3));
            final above = target != null && target.center.dy > safe.center.dy;
            final available = target == null
                ? safe.height
                : above
                ? target.top - safe.top - 14.0
                : safe.bottom - target.bottom - 14.0;
            final height = available
                .clamp(math.min(190.0, safe.height), safe.height)
                .toDouble();
            return BlockSemantics(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: AbsorbPointer(
                      child: CustomPaint(
                        painter: _Spotlight(target, context.signal),
                      ),
                    ),
                  ),
                  Positioned.fromRect(
                    rect: Rect.fromLTWH(
                      safe.left,
                      above ? safe.top : safe.bottom - height,
                      safe.width,
                      height,
                    ),
                    child: Align(
                      alignment: above
                          ? Alignment.bottomCenter
                          : Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 430),
                        child: TweenAnimationBuilder<double>(
                          key: ValueKey(_index),
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 150),
                          tween: Tween(begin: 0, end: 1),
                          curve: Curves.easeOut,
                          builder: (_, opacity, child) =>
                              Opacity(opacity: opacity, child: child),
                          child: _card(context, step),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
    child: const SizedBox.shrink(),
  );

  Widget _card(BuildContext context, TutorialStep step) {
    final colors = context.appColors;
    final t = context.t.tutorial;
    final last = _index == widget.steps.length - 1;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 24;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
      decoration: context.panel(radius: 26, tint: context.signal),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    widget.section,
                    maxLines: 1,
                    style: TextStyle(
                      color: context.signal,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Text(
                largeText
                    ? '${_index + 1}/${widget.steps.length}'
                    : '${_index + 1} / ${widget.steps.length}',
                textDirection: TextDirection.ltr,
                style: TextStyle(fontSize: 13, color: colors.mutedForeground),
              ),
              const SizedBox(width: 8),
              if (MediaQuery.sizeOf(context).width < 370 ||
                  MediaQuery.textScalerOf(context).scale(14) > 17)
                IconButton(
                  onPressed: widget.onSkip,
                  tooltip: t.skipTour,
                  icon: const Icon(Icons.close, size: 20),
                )
              else
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: colors.foreground,
                  ),
                  onPressed: widget.onSkip,
                  child: Text(t.skip),
                ),
            ],
          ),
          Row(
            children: [
              for (var i = 0; i < widget.steps.length; i++)
                Expanded(
                  child: Container(
                    height: 3,
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      color: i <= _index
                          ? context.signal
                          : colors.foreground.withValues(alpha: .12),
                    ),
                  ),
                ),
            ],
          ),
          Flexible(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Scrollbar(
                thumbVisibility: true,
                controller: _copyScroll,
                child: SingleChildScrollView(
                  controller: _copyScroll,
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          step.title,
                          style: TextStyle(
                            fontSize: MediaQuery.sizeOf(context).height < 650
                                ? 18
                                : 22,
                            height: 1.15,
                            fontWeight: FontWeight.w600,
                            color: colors.foreground,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          step.description,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.4,
                            color: colors.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              if (_index > 0) ...[
                IconButton.filledTonal(
                  tooltip: t.back,
                  onPressed: () => _move(_index - 1),
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(50),
                    backgroundColor: colors.muted,
                    foregroundColor: colors.foreground,
                  ),
                  icon: const BackButtonIcon(),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: EvolveButton(
                  label: last ? widget.lastLabel : t.next,
                  onPressed: () => _move(_index + 1),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Spotlight extends CustomPainter {
  const _Spotlight(this.target, this.color);
  final Rect? target;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    final cutout = target == null
        ? null
        : RRect.fromRectAndRadius(
            target!,
            Radius.circular(target!.width <= 80 ? 40 : 16),
          );
    if (cutout != null) path.addRRect(cutout);
    canvas.drawPath(path, Paint()..color = const Color(0xAD030712));
    if (cutout != null) {
      canvas.drawRRect(
        cutout,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_Spotlight old) =>
      target != old.target || color != old.color;
}

import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../i18n/translations.g.dart';
import 'evolve_surface.dart';

enum FieldShape { tide, summit, pulse }

/// A single, responsive heading for each of the three main pages. The
/// action remains independently tappable when space for the dial runs out.
class EvolveHeader extends StatelessWidget {
  const EvolveHeader({
    super.key,
    required this.title,
    required this.action,
    this.shape = FieldShape.tide,
    this.progress,
  });

  final FieldShape shape;
  final String title;
  final Widget action;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 680;
    final scaled = MediaQuery.textScalerOf(context).scale(16) > 22;
    final diameter = compact ? 76.0 : 104.0;
    final showDial =
        progress != null && !scaled && MediaQuery.sizeOf(context).width >= 340;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 6, 16, compact ? 6 : 12),
      child: Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: context.panel(radius: 26, tint: context.signal),
        child: Stack(
          alignment: AlignmentDirectional.centerStart,
          children: [
            Positioned.fill(child: EvolveField(shape: shape)),
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                20,
                compact ? 10 : 21,
                showDial ? diameter + 27 : 18,
                compact ? 6 : 17,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        title,
                        maxLines: 1,
                        style: Theme.of(context).textTheme.headlineLarge
                            ?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: compact ? 34 : 43,
                              height: 1.14,
                              letterSpacing:
                                  Directionality.of(context) ==
                                      TextDirection.rtl
                                  ? 0
                                  : -1.95,
                            ),
                      ),
                    ),
                  ),
                  action,
                ],
              ),
            ),
            if (showDial)
              PositionedDirectional(
                end: 15,
                child: EvolveDial(value: progress!, diameter: diameter),
              ),
          ],
        ),
      ),
    );
  }
}

/// A fine mesh made of two folded ribbons. No assets, background timers,
/// or screen-size-specific crops. Keep the leading edge clear for type.
class EvolveField extends StatelessWidget {
  const EvolveField({super.key, this.shape = FieldShape.tide});
  final FieldShape shape;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: ClipRect(
          child: CustomPaint(
            painter: _FieldPainter(
              context.signal,
              shape,
              context.isNight,
              Directionality.of(context) == TextDirection.rtl,
            ),
          ),
        ),
      ),
    );
  }
}

class _FieldPainter extends CustomPainter {
  const _FieldPainter(this.tint, this.shape, this.dark, this.rtl);
  final FieldShape shape;
  final Color tint;
  final bool dark;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;
    if (rtl) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    final hue = HSVColor.fromColor(tint);
    Color shift(double angle) => hue
        .withHue((hue.hue + angle) % 360)
        .withSaturation(dark ? .67 : .8)
        .withValue(dark ? 1 : .86)
        .toColor();
    final cool = shift(45);
    final bright = shift(-18);
    final rect = Offset.zero & size;
    void light(double x, double y, Color color, double alpha) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(w * x, h * y),
            math.min(w * .46, h * 1.35),
            [color.withValues(alpha: alpha), color.withValues(alpha: 0)],
          ),
      );
    }

    light(.82, .1, cool, dark ? .48 : .22);
    light(.74, .94, bright, dark ? .32 : .17);

    // Every section has its own silhouette but shares the same stroke,
    // fade and color intervals. At folds, converging lines catch the light.
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .65;
    for (final back in [true, false]) {
      final alpha = (back ? .42 : .95) * (dark ? 1 : .62);
      paint.shader = ui.Gradient.linear(
        Offset(w * .25, 0),
        Offset(w, 0),
        [
          tint.withValues(alpha: 0),
          cool.withValues(alpha: .14 * alpha),
          (back ? cool : tint).withValues(alpha: alpha * .9),
          (back ? bright : cool).withValues(alpha: .65 * alpha),
          (back ? tint : bright).withValues(alpha: alpha),
        ],
        [0, .28, .54, .77, 1],
      );
      for (var i = 0; i <= 36; i++) {
        final t = i / 36;
        final path = Path()..moveTo(w * .16, h * (.82 + t * .17));
        void curve(
          double a,
          double b,
          double c,
          double d,
          double x,
          double y,
        ) => path.cubicTo(w * a, h * b, w * c, h * d, w * x, h * y);
        if (back) {
          curve(.55, 1.25 - .41 * t, .57, -.52 + 1.36 * t, .81, .38 + .21 * t);
          curve(.97, .98 - .12 * t, 1.04, .52 - t, 1.12, .38);
        } else {
          switch (shape) {
            case FieldShape.tide:
              curve(
                .57,
                1.12 + t * .22,
                .58,
                .38 + t * .69,
                .77,
                .35 + .16 * t,
              );
              curve(.92, .33 - t * .25, .97, .75 - t * .92, 1.12, .6 - .56 * t);
            case FieldShape.summit:
              curve(
                .53,
                .84 + t * .55,
                .63,
                -.14 + t * .93,
                .71,
                .31 + t * .29,
              );
              curve(.79, .76 - t * .12, .89, 1.35 - t * 1.15, 1.1, .08);
            case FieldShape.pulse:
              curve(.66, 1.1 - t * .3, .61, -.25 + t * .89, .73, .5 + t * .24);
              curve(.84, 1.18 - t * .15, .85, -.47 + t * 1.32, 1.09, .43);
          }
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_FieldPainter old) =>
      old.shape != shape ||
      old.tint != tint ||
      old.dark != dark ||
      old.rtl != rtl;
}

/// A watch-style readout. Only the sweep animates. The number and the
/// accessibility value always reflect the saved state immediately.
class EvolveDial extends StatelessWidget {
  const EvolveDial({super.key, required this.value, required this.diameter});
  final double value;
  final double diameter;

  @override
  Widget build(BuildContext context) {
    final percent = MaterialLocalizations.of(
      context,
    ).formatDecimal((value * 100).round());
    return Semantics(
      label: context.t.common.completed,
      value: '$percent%',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: diameter,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: value),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 520),
          curve: Curves.easeOutCubic,
          builder: (context, progress, child) => CustomPaint(
            painter: _DialPainter(
              context.signal,
              context.appColors.card,
              progress,
            ),
            child: child,
          ),
          child: Center(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: diameter * .18),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text.rich(
                  TextSpan(
                    text: percent,
                    children: [
                      TextSpan(
                        text: '%',
                        style: TextStyle(
                          fontSize: diameter * .15,
                          letterSpacing: -.5,
                        ),
                      ),
                    ],
                  ),
                  style: TextStyle(
                    color: context.appColors.foreground,
                    fontSize: diameter * .29,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -1.4,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  const _DialPainter(this.tint, this.base, this.value);
  final Color tint;
  final Color base;
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final paint = Paint();
    canvas.drawCircle(center, r, paint..color = base.withValues(alpha: .91));
    final track = Rect.fromCircle(center: center, radius: r * .76);
    const start = -math.pi / 2;
    final sweep = 2 * math.pi * value;
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * .093
      ..strokeCap = StrokeCap.round
      ..color = tint.withValues(alpha: .16);
    canvas.drawArc(track, 0, 2 * math.pi, false, paint);
    if (value > 0) {
      final hue = HSVColor.fromColor(tint);
      paint.color = tint;
      paint.shader = ui.Gradient.sweep(
        center,
        [hue.withHue((hue.hue + 38) % 360).toColor(), tint],
        null,
        TileMode.clamp,
        0,
        math.pi * 2,
        Matrix4.rotationZ(start).storage,
      );
      canvas.drawArc(track, start, sweep, false, paint);
      paint.shader = null;
      if (value < 1) {
        final tip =
            center + Offset.fromDirection(start + sweep, track.width / 2);
        canvas.drawCircle(tip, r * .054, Paint()..color = tint);
        canvas.drawCircle(tip, r * .027, Paint()..color = base);
      }
    }
    paint.strokeWidth = r * .022;
    for (var i = 0; i < 60; i++) {
      final p = Offset.fromDirection(start + math.pi * i / 30, r);
      paint.color = tint.withValues(alpha: i < 60 * value ? .95 : .26);
      canvas.drawLine(
        center + p * .86,
        center + p * (i % 5 == 0 ? .97 : .925),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.value != value || old.tint != tint || old.base != base;
}

class EvolveMark extends StatelessWidget {
  const EvolveMark({super.key});
  @override
  Widget build(BuildContext context) {
    final ink = context.appColors.foreground;
    return Semantics(
      label: 'Evolve',
      image: true,
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.skewX(-.37),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final width in [22.0, 15.0, 22.0])
              Container(
                width: width,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: 1.55),
                decoration: BoxDecoration(
                  color: width == 15 ? context.signal : ink,
                  borderRadius: BorderRadius.circular(1.2),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One selection pattern for horizontal lists of varying length. Keep
/// labels at their natural width for German, Arabic and larger text sizes.
class EvolveTabs extends StatefulWidget {
  const EvolveTabs({
    super.key,
    required this.labels,
    required this.index,
    required this.onTap,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onTap;
  @override
  State<EvolveTabs> createState() => _EvolveTabsState();
}

class _EvolveTabsState extends State<EvolveTabs> with TickerProviderStateMixin {
  late TabController _controller = _makeController();
  TabController _makeController() => TabController(
    length: widget.labels.length,
    vsync: this,
    initialIndex: widget.index,
    animationDuration: const Duration(milliseconds: 220),
  );

  @override
  void didUpdateWidget(EvolveTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.labels.length != oldWidget.labels.length) {
      _controller.dispose();
      _controller = _makeController();
    } else if (_controller.index != widget.index) {
      _controller.animateTo(widget.index);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TabBar(
    controller: _controller,
    tabAlignment: TabAlignment.start,
    isScrollable: true,
    dividerColor: Colors.transparent,
    labelColor: context.signal,
    unselectedLabelColor: context.appColors.mutedForeground,
    indicator: BoxDecoration(
      color: context.signal.withValues(alpha: .13),
      borderRadius: BorderRadius.circular(14),
    ),
    indicatorSize: TabBarIndicatorSize.tab,
    indicatorPadding: const EdgeInsets.symmetric(vertical: 5),
    labelPadding: EdgeInsets.symmetric(
      horizontal: MediaQuery.sizeOf(context).width < 365 ? 9 : 12,
    ),
    labelStyle: const TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      letterSpacing: -.25,
    ),
    splashBorderRadius: BorderRadius.circular(32),
    onTap: widget.onTap,
    tabs: [
      for (final label in widget.labels)
        Tab(
          text: label,
          height: math.max(
            46,
            MediaQuery.textScalerOf(context).scale(14) * 1.5 + 14,
          ),
        ),
    ],
  );
}

/// Compact wordmark for the first-run and account screens.
class EvolveBanner extends StatelessWidget {
  const EvolveBanner({super.key, this.height = 98});
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: context.panel(tint: context.signal),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        alignment: AlignmentDirectional.centerStart,
        children: [
          const Positioned.fill(child: EvolveField()),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 22, end: 16),
            child: Row(
              children: [
                const ExcludeSemantics(child: EvolveMark()),
                const SizedBox(width: 12),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'Evolve',
                      style: TextStyle(
                        color: context.appColors.foreground,
                        fontSize: 26,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -1.2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Reserve room for the interactive content below a heading, even when
/// Dynamic Type or the keyboard leaves little vertical space. The title,
/// tabs and date controls can scroll together if they outgrow that space.
class EvolvePageColumn extends StatelessWidget {
  const EvolvePageColumn({
    super.key,
    required this.header,
    required this.body,
    this.footer,
  });

  final List<Widget> header;
  final Widget body;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final tight =
                constraints.maxHeight < 360 ||
                MediaQuery.textScalerOf(context).scale(16) > 24;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (tight)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: constraints.maxHeight * .62,
                    ),
                    child: ListView(
                      primary: false,
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      children: header,
                    ),
                  )
                else
                  ...header,
                Expanded(child: body),
              ],
            );
          },
        ),
      ),
      ?footer,
    ],
  );
}

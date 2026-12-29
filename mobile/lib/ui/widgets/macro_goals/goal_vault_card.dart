import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme.dart';
import '../../../i18n/translations.g.dart';

class GoalVaultCard extends StatefulWidget {
  const GoalVaultCard({
    super.key,
    required this.completed,
    required this.onOpen,
  });

  final int completed;
  final ValueChanged<Rect> onOpen;

  @override
  State<GoalVaultCard> createState() => _GoalVaultCardState();
}

class _GoalVaultCardState extends State<GoalVaultCard> {
  bool pressed = false;

  @override
  Widget build(BuildContext context) {
    final t = context.t.macroGoals;
    const ink = Colors.white;
    const accent = Color(0xffffe0b7);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final radius = BorderRadius.circular(context.appColors.isClassic ? 14 : 20);
    const stackColor = Color(0xff9a86ff);
    Widget layer(double inset, double depth, double alpha) => Positioned(
      left: inset,
      right: inset,
      bottom: 9 - depth,
      top: 16,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          color: stackColor.withValues(alpha: alpha),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 9),
      child: Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => pressed = true),
          onTapCancel: () => setState(() => pressed = false),
          onTapUp: (_) => setState(() => pressed = false),
          onTap: () {
            final box = context.findRenderObject()! as RenderBox;
            widget.onOpen(
              box.localToGlobal(const Offset(0, 2)) &
                  Size(box.size.width, box.size.height - 20),
            );
          },
          child: AnimatedScale(
            duration: Duration(milliseconds: reduce ? 0 : 140),
            scale: pressed ? .975 : 1,
            child: Stack(
              children: [
                layer(22, 9, .21),
                layer(10, 5, .45),
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      color: const Color(0xff242143),
                      border: Border.all(color: const Color(0x447f76db)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned.fill(
                          child: Transform.flip(
                            flipX: rtl,
                            child: const CustomPaint(painter: _SummitPainter()),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            20,
                            17,
                            14,
                            17,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      t.goalHistory,
                                      style: const TextStyle(
                                        color: ink,
                                        fontSize: 19,
                                        height: 1.2,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: -.45,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    AnimatedSwitcher(
                                      duration: Duration(
                                        milliseconds: reduce ? 0 : 300,
                                      ),
                                      transitionBuilder: (child, a) =>
                                          FadeTransition(
                                            opacity: a,
                                            child: SlideTransition(
                                              position: Tween(
                                                begin: const Offset(0, .35),
                                                end: Offset.zero,
                                              ).animate(a),
                                              child: child,
                                            ),
                                          ),
                                      child: Row(
                                        key: ValueKey(widget.completed),
                                        children: [
                                          const Icon(
                                            LucideIcons.circleCheck,
                                            size: 14,
                                            color: accent,
                                          ),
                                          const SizedBox(width: 5),
                                          Flexible(
                                            child: Text(
                                              widget.completed == 1
                                                  ? t.historySingle
                                                  : t.historyCount(
                                                      count: widget.completed,
                                                    ),
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                                color: accent,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(0x68251e4c),
                                ),
                                child: Icon(
                                  rtl
                                      ? LucideIcons.chevronLeft
                                      : LucideIcons.chevronRight,
                                  size: 16,
                                  color: ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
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

/// A small sunset lithograph. Keep the text side in deep shadow.
class _SummitPainter extends CustomPainter {
  const _SummitPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final sky = Offset.zero & size;
    final sun = Offset(.741 * w, .44 * h);
    canvas.drawRect(
      sky,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(.48, -.10),
          radius: 1.65,
          colors: [
            Color(0xffffb693),
            Color(0xffae78ba),
            Color(0xff635598),
            Color(0xff272449),
          ],
        ).createShader(sky),
    );
    final random = math.Random(24);
    for (int i = 0; i < 58; i++) {
      final point = Offset(
        w * (.37 + .63 * random.nextDouble()),
        h * random.nextDouble() * .57,
      );
      canvas.drawCircle(
        point,
        .25 + random.nextDouble() * .65,
        Paint()..color = Colors.white70,
      );
    }
    for (final r in [29.0, 39.0, 51.0]) {
      canvas.drawCircle(
        sun,
        r,
        Paint()
          ..color = Colors.white24
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7,
      );
    }
    canvas.drawCircle(sun, 16, Paint()..color = const Color(0xffffe6bf));
    void ridge(int color, List<Offset> points) {
      final path = Path()..moveTo(0, h);
      for (final point in points) {
        path.lineTo(w * point.dx, h * point.dy);
      }
      canvas.drawPath(
        path
          ..lineTo(w, h)
          ..close(),
        Paint()..color = Color(color),
      );
    }

    ridge(0xff91639c, const [
      Offset(0, .6),
      Offset(.44, .56),
      Offset(.52, .45),
      Offset(.58, .54),
      Offset(.67, .40),
      Offset(.73, .60),
      Offset(.78, .55),
      Offset(.83, .44),
      Offset(.9, .57),
      Offset(1, .32),
    ]);
    ridge(0xff634886, const [
      Offset(0, .7),
      Offset(.42, .68),
      Offset(.52, .53),
      Offset(.58, .63),
      Offset(.61, .59),
      Offset(.65, .68),
      Offset(.72, .74),
      Offset(.79, .53),
      Offset(.82, .58),
      Offset(.91, .35),
      Offset(1, .58),
    ]);
    ridge(0xff443577, const [
      Offset(0, .8),
      Offset(.42, .48),
      Offset(.52, .69),
      Offset(.59, .49),
      Offset(.63, .64),
      Offset(.66, .68),
      Offset(.74, .84),
      Offset(.83, .65),
      Offset(.89, .73),
      Offset(1, .50),
    ]);
    ridge(0xff2e2859, const [
      Offset(0, .69),
      Offset(.48, .66),
      Offset(.55, .78),
      Offset(.59, .73),
      Offset(.69, .96),
      Offset(.77, .85),
      Offset(.82, .83),
      Offset(.9, .63),
      Offset(.96, .7),
      Offset(1, .6),
    ]);
    ridge(0xff201e44, const [
      Offset(0, .7),
      Offset(.41, .69),
      Offset(.5, .75),
      Offset(.63, .94),
      Offset(.71, 1),
      Offset(.83, .92),
      Offset(.89, .82),
      Offset(.94, .83),
      Offset(1, .72),
    ]);
    canvas.drawRect(
      sky,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xff252246), Color(0xed292448), Color(0x00292448)],
          stops: [0, .36, .66],
        ).createShader(sky),
    );
  }

  @override
  bool shouldRepaint(_SummitPainter old) => false;
}

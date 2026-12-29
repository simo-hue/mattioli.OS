part of '../../../widgets/macro_goals/goal_item_widget.dart';

extension _ClassicGoalLayout on _GoalItemWidgetState {
  Widget _buildClassic(
    BuildContext context,
    GoalStatus status,
    Color? catColor,
  ) {
    final goal = widget.goal;
    final isCompleted = status == GoalStatus.completed;
    final isFailed = status == GoalStatus.failed;
    final isActive = status == GoalStatus.active;

    // ── Card colors based on status / category ─────────────────────────────
    Color borderColor;
    Color bgColor;

    if (isCompleted) {
      borderColor = const Color(0xFF10B981).withValues(alpha: 0.15);
      bgColor = const Color(0xFF10B981).withValues(alpha: 0.05);
    } else if (isFailed) {
      borderColor = context.appColors.destructive.withValues(alpha: 0.2);
      bgColor = context.appColors.destructive.withValues(alpha: 0.06);
    } else {
      // active
      borderColor = catColor != null
          ? catColor.withValues(alpha: 0.3)
          : context.appColors.border;
      bgColor = catColor != null
          ? catColor.withValues(alpha: 0.08)
          : context.appColors.card.withValues(alpha: 0.4);
    }

    // ── Checkbox appearance ────────────────────────────────────────────────
    Widget checkbox() {
      Color checkBg;
      Color checkBorder;
      Widget? icon;

      if (isCompleted) {
        checkBg = const Color(0xFF10B981);
        checkBorder = const Color(0xFF10B981);
        icon = _revealCheck(
          Icon(Icons.check, color: context.appColors.background, size: 12),
        );
      } else if (isFailed) {
        checkBg = context.appColors.destructive;
        checkBorder = context.appColors.destructive;
        icon = const Icon(Icons.close, color: Colors.white, size: 12);
      } else {
        checkBg = Colors.transparent;
        checkBorder = context.appColors.border;
        icon = null;
      }

      return AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: checkBg,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: checkBorder, width: 1.5),
        ),
        child: icon != null ? Center(child: icon) : null,
      );
    }

    final a11yStatus = isCompleted
        ? context.t.a11y.statusCompleted
        : isFailed
        ? context.t.a11y.statusFailed
        : context.t.a11y.statusActive;

    return AnimatedScale(
      duration: const Duration(milliseconds: 300),
      scale: _isPressed ? 0.98 : 1.0,
      curve: Curves.easeOutBack,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Semantics(
          button: true,
          container: true,
          excludeSemantics: true,
          label: '${goal.title}, $a11yStatus',
          hint: context.t.a11y.toggleHint,
          onTap: _cycleStatus,
          child: GestureDetector(
            onTapDown: (_) => _setPressed(true),
            onTapUp: (_) => _setPressed(false),
            onTapCancel: () => _setPressed(false),
            onTap: _cycleStatus,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderColor, width: 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      // Checkbox
                      Container(key: widget.checkboxKey, child: checkbox()),
                      const SizedBox(width: 12),

                      // Category dot (if set)
                      if (catColor != null && isActive) ...[
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: catColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],

                      // Title
                      Expanded(
                        child: Text(
                          goal.title,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: isCompleted
                                ? Theme.of(
                                    context,
                                  ).colorScheme.primary.withValues(alpha: 0.7)
                                : isFailed
                                ? context.appColors.destructive.withValues(
                                    alpha: 0.7,
                                  )
                                : context.appColors.foreground,
                            decoration: (isCompleted || isFailed)
                                ? TextDecoration.lineThrough
                                : TextDecoration.none,
                            decorationColor: isCompleted
                                ? Theme.of(
                                    context,
                                  ).colorScheme.primary.withValues(alpha: 0.5)
                                : context.appColors.destructive.withValues(
                                    alpha: 0.5,
                                  ),
                          ),
                        ),
                      ),

                      const SizedBox(width: 8),

                      // ── Action buttons (swipe-reveal via long-press or always shown) ─
                      _ActionButtons(
                        catColor: catColor,
                        onCategory: _showCategorySheet,
                        onReschedule: _reschedule,
                        onEdit: _showEditDialog,
                        onDelete: _showDeleteConfirm,
                        categoryKey: widget.categoryKey,
                        rescheduleKey: widget.rescheduleKey,
                        editKey: widget.editKey,
                        deleteKey: widget.deleteKey,
                      ),
                    ],
                  ),
                  // ── Numeric-target progress bar (dark until the flag flips) ─
                  if (MacroTargetsConfig.enabled && goal.hasNumericTarget)
                    _buildProgressBar(
                      context,
                      goal,
                      catColor,
                      isCompleted: isCompleted,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Compact action buttons ─────────────────────────────────────────────────

class _ActionButtons extends StatelessWidget {
  final Color? catColor;
  final VoidCallback onCategory;
  final VoidCallback onReschedule;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final GlobalKey? categoryKey;
  final GlobalKey? rescheduleKey;
  final GlobalKey? editKey;
  final GlobalKey? deleteKey;

  const _ActionButtons({
    required this.catColor,
    required this.onCategory,
    required this.onReschedule,
    required this.onEdit,
    required this.onDelete,
    this.categoryKey,
    this.rescheduleKey,
    this.editKey,
    this.deleteKey,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Category dot button
        Container(
          key: categoryKey,
          child: _IconBtn(
            onTap: onCategory,
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: catColor?.withValues(alpha: 0.7) ?? Colors.transparent,
                shape: BoxShape.circle,
                border: Border.all(
                  color:
                      catColor?.withValues(alpha: 0.9) ??
                      context.appColors.border,
                  width: 1.5,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 2),
        Container(
          key: rescheduleKey,
          child: _IconBtn(
            onTap: onReschedule,
            child: Icon(
              LucideIcons.calendarClock,
              size: 14,
              color: context.appColors.mutedForeground,
            ),
          ),
        ),
        const SizedBox(width: 2),
        Container(
          key: editKey,
          child: _IconBtn(
            onTap: onEdit,
            child: Icon(
              LucideIcons.pencil,
              size: 14,
              color: context.appColors.mutedForeground,
            ),
          ),
        ),
        const SizedBox(width: 2),
        Container(
          key: deleteKey,
          child: _IconBtn(
            onTap: onDelete,
            child: Icon(
              LucideIcons.trash2,
              size: 14,
              color: context.appColors.destructive.withValues(alpha: 0.7),
            ),
          ),
        ),
      ],
    );
  }
}

class _IconBtn extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;

  const _IconBtn({required this.child, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(padding: const EdgeInsets.all(6), child: child),
    );
  }
}

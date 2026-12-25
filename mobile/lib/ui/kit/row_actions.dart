import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';

/// Keep the row body free for horizontal paging. Dragging the trailing
/// handle or long pressing the row opens the same accessible actions.
class RowActions extends StatelessWidget {
  const RowActions({
    super.key,
    this.handleKey,
    required this.onOpen,
    required this.child,
  });
  final Key? handleKey;
  final VoidCallback onOpen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: onOpen,
      child: Row(
        children: [
          Expanded(child: child),
          GestureDetector(
            onHorizontalDragEnd: (details) {
              if ((details.primaryVelocity ?? 0).abs() > 100) onOpen();
            },
            child: IconButton(
              key: handleKey,
              tooltip: MaterialLocalizations.of(context).moreButtonTooltip,
              onPressed: onOpen,
              icon: Icon(
                LucideIcons.ellipsis,
                size: 17,
                color: context.appColors.mutedForeground.withValues(alpha: .8),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

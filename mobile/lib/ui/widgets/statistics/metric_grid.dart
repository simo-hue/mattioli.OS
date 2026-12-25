import 'package:flutter/material.dart';

/// Let each pair grow with its longest localized label. Use one column when
/// larger text leaves too little room for a value in half the available width.
class MetricGrid extends StatelessWidget {
  const MetricGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final single =
          constraints.maxWidth < MediaQuery.textScalerOf(context).scale(220);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i += single ? 1 : 2) ...[
            if (i > 0) const SizedBox(height: 12),
            if (single || i + 1 == children.length)
              children[i]
            else
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: children[i]),
                    const SizedBox(width: 12),
                    Expanded(child: children[i + 1]),
                  ],
                ),
              ),
          ],
        ],
      );
    },
  );
}

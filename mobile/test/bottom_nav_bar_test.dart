import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mattioli_os/core/theme.dart';
import 'package:mattioli_os/i18n/translations.g.dart';
import 'package:mattioli_os/ui/widgets/bottom_nav_bar.dart';

void main() {
  const addKey = ValueKey('add');
  final add = find.byKey(addKey);

  Future<void> showBar(
    WidgetTester tester,
    int index, {
    bool reduced = false,
    bool compact = false,
    bool rtl = false,
  }) async {
    tester.view.physicalSize = Size(compact ? 320 : 390, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: TranslationProvider(
          child: MaterialApp(
            theme: AppTheme.darkTheme(null),
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: reduced),
                child: Directionality(
                  textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                  child: Scaffold(
                    bottomNavigationBar: AppBottomNavBar(
                      currentIndex: index,
                      manageKey: addKey,
                      onTap: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  double visibleWidth(WidgetTester tester) =>
      tester.getBottomRight(add).dx - tester.getTopLeft(add).dx;

  for (final (index, compact, rtl) in [(0, false, false), (2, true, true)]) {
    testWidgets('Dock eases to tab $index and back without a jump', (
      tester,
    ) async {
      await showBar(tester, 1, compact: compact, rtl: rtl);
      final pill = find.byType(AnimatedAlign);
      final homeRect = tester.getRect(pill);
      final full = visibleWidth(tester);
      expect(full, greaterThanOrEqualTo(48));

      await showBar(tester, index, compact: compact, rtl: rtl);
      expect(add.hitTestable(), findsNothing);
      expect(visibleWidth(tester), closeTo(full, .01));
      await tester.pump(const Duration(milliseconds: 140));
      final leaving = tester.getRect(pill);
      expect(visibleWidth(tester), inExclusiveRange(0, full));
      expect(add.hitTestable(), findsNothing);
      await tester.pumpAndSettle();
      final awayRect = tester.getRect(pill);
      expect(add, findsNothing);
      expect(
        leaving.center.dx,
        inExclusiveRange(
          rtl ? awayRect.center.dx : homeRect.center.dx,
          rtl ? homeRect.center.dx : awayRect.center.dx,
        ),
      );
      expect(leaving.center.dy, homeRect.center.dy);

      await showBar(tester, 1, compact: compact, rtl: rtl);
      await tester.pump(const Duration(milliseconds: 140));
      expect(visibleWidth(tester), inExclusiveRange(0, full));
      await tester.pumpAndSettle();
      expect(add.hitTestable(), findsOneWidget);
      expect(tester.getRect(pill), homeRect);
    });
  }

  testWidgets('Reversing mid-transition keeps the current button size', (
    tester,
  ) async {
    await showBar(tester, 1);
    await showBar(tester, 2);
    await tester.pump(const Duration(milliseconds: 120));
    final width = visibleWidth(tester);
    await showBar(tester, 1);
    expect(visibleWidth(tester), closeTo(width, .01));
    await tester.pumpAndSettle();
    expect(visibleWidth(tester), greaterThan(width));
    await showBar(tester, 0);
    await tester.pumpAndSettle();
    await showBar(tester, 2);
    await tester.pump(const Duration(milliseconds: 140));
    expect(add, findsNothing);
  });

  testWidgets('Reduced motion changes the action immediately', (tester) async {
    await showBar(tester, 0, reduced: true);
    await showBar(tester, 1, reduced: true);
    expect(add.hitTestable(), findsOneWidget);
    await showBar(tester, 2, reduced: true);
    expect(add, findsNothing);
  });
}

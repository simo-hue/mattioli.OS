part of '../../../widgets/macro_goals/macro_goals_stats_view.dart';

class ClassicMacroGoalsStatsView extends ConsumerStatefulWidget {
  const ClassicMacroGoalsStatsView({super.key});

  @override
  ConsumerState<ClassicMacroGoalsStatsView> createState() =>
      _ClassicMacroGoalsStatsViewState();
}

class _ClassicMacroGoalsStatsViewState
    extends ConsumerState<ClassicMacroGoalsStatsView>
    with _GoalCharts<ClassicMacroGoalsStatsView> {
  String _selectedYear = 'all';

  @override
  Widget build(BuildContext context) {
    final allGoals = ref.watch(macroGoalsProvider).goals;

    final settings = ref.watch(settingsProvider);
    if (!settings.isPro && _selectedYear != 'all') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _selectedYear = 'all');
        }
      });
    }

    // Distinct years for dropdown
    final years = allGoals.map((g) => g.year).whereType<int>().toSet().toList()
      ..sort((a, b) => b.compareTo(a));

    if (!years.contains(DateTime.now().year)) {
      years.insert(0, DateTime.now().year);
    }

    final statsAsync = ref.watch(macroGoalsStatsProvider(_selectedYear));

    return statsAsync.when(
      data: (stats) {
        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header & Year Selector
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 8,
                children: [
                  Text(
                    context.t.macroGoals.classicPerformanceAnalysis,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: context.appColors.foreground,
                      letterSpacing: -0.5,
                    ),
                  ),
                  _buildYearSelector(years),
                ],
              ),
              const SizedBox(height: 20),

              if (_selectedYear == 'all')
                ..._buildGlobalContent(stats)
              else
                ..._buildSingleYearContent(stats),
            ],
          ),
        );
      },
      loading: () => const SizedBox(
        height: 300,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (err, stack) => SizedBox(
        height: 300,
        child: Center(
          child: EvolveAsyncError(
            error: err,
            stackTrace: stack,
            context: '[Stats] macro goals',
          ),
        ),
      ),
    );
  }

  List<Widget> _buildSingleYearContent(Map<String, dynamic> stats) {
    final categories = ref.watch(macroGoalCategoriesProvider).value ?? [];
    final totalGoals = stats['total_goals'] as int? ?? 0;
    final completedGoals = stats['completed_goals'] as int? ?? 0;
    final successRate = stats['success_rate'] as int? ?? 0;
    final trendPositive = successRate > 50;

    final bestCategoryKey = stats['best_category'] as String?;
    String bestCategory = 'N/A';
    try {
      bestCategory = categories
          .firstWhere((c) => c.key == bestCategoryKey)
          .label;
    } catch (_) {
      bestCategory = categoryLabel(bestCategoryKey) ?? 'N/A';
    }
    final bestCatRate = stats['best_category_rate'] as int? ?? 0;

    final bestMonthIdx = stats['best_month'] as int?;
    final bestMonthRate = stats['best_month_rate'] as int? ?? 0;

    final bestTypeStr = stats['best_type'] as String?;
    String bestTypeLabel = 'N/A';
    if (bestTypeStr != null) {
      bestTypeLabel = _goalTypeLabel(bestTypeStr);
    }
    final bestTypeRate = stats['best_type_rate'] as int? ?? 0;

    return [
      Row(
        children: [
          Expanded(
            child: _buildHighlightCard(
              title: context.t.macroGoals.strength,
              value: bestCategory,
              subtitle: '$bestCatRate% ${context.t.common.ofCompletion}',
              icon: LucideIcons.zap,
              color: const Color(0xFFA855F7),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildHighlightCard(
              title: context.t.macroGoals.bestMonth,
              value: (bestMonthIdx != null && bestMonthIdx > 0)
                  ? _monthLabel(bestMonthIdx, abbreviated: true)
                  : context.t.common.none,
              subtitle: '$bestMonthRate% ${context.t.macroGoals.successRate2}',
              icon: LucideIcons.trophy,
              color: const Color(0xFFF59E0B),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      _buildHighlightCard(
        title: context.t.macroGoals.effectiveType,
        value: bestTypeLabel,
        subtitle: '$bestTypeRate% ${context.t.macroGoals.successRate2}',
        icon: LucideIcons.brainCircuit,
        color: Theme.of(context).colorScheme.primary,
        fullWidth: true,
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: _buildKpiCard(
              context.t.common.total,
              '$totalGoals',
              LucideIcons.target,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildKpiCard(
              context.t.common.completed,
              '$completedGoals',
              LucideIcons.circleCheck,
              color: const Color(0xFF10B981),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: _buildKpiCard(
              context.t.macroGoals.success2,
              '$successRate%',
              LucideIcons.trophy,
              color: const Color(0xFFFBBF24),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildKpiCard(
              context.t.macroGoals.trend,
              (trendPositive
                  ? context.t.statistics.growth
                  : context.t.statistics.decline),
              trendPositive ? LucideIcons.trendingUp : LucideIcons.trendingDown,
              color: const Color(0xFF60A5FA),
            ),
          ),
        ],
      ),
      const SizedBox(height: 24),
      _buildAreaChartCard(stats['cumulative_monthly'] as List<dynamic>? ?? []),
      const SizedBox(height: 16),
      _buildCategoryRadarCard(stats['category_rates'] as List<dynamic>? ?? []),
      const SizedBox(height: 16),
      _buildQuarterlyBarCard(
        stats['quarterly_activity'] as List<dynamic>? ?? [],
      ),
      const SizedBox(height: 16),
      _buildMonthlyComposedCard(
        stats['monthly_composed'] as List<dynamic>? ?? [],
      ),
      const SizedBox(height: 16),
      _buildCategoryPieCard(
        stats['category_distribution'] as List<dynamic>? ?? [],
        categories,
      ),
      const SizedBox(height: 48),
    ];
  }

  List<Widget> _buildGlobalContent(Map<String, dynamic> stats) {
    final categories = ref.watch(macroGoalCategoriesProvider).value ?? [];
    final total = stats['total_goals'] as int? ?? 0;
    final comp = stats['completed_goals'] as int? ?? 0;
    final succ = total > 0 ? (comp / total * 100).round() : 0;

    final bestYear = stats['best_year'] as int?;
    final bestYearRate = stats['best_year_rate'] as int? ?? 0;
    final mostProdYear = stats['most_productive_year'] as int?;
    final mostProdCount = stats['most_productive_count'] as int? ?? 0;

    final yearProgression = stats['year_progression'] as List<dynamic>? ?? [];
    final List<int> sortedYears = [];
    for (var item in yearProgression) {
      if (item is Map<String, dynamic>) {
        final y = item['year'] as int?;
        if (y != null) sortedYears.add(y);
      }
    }
    sortedYears.sort();

    return [
      Row(
        children: [
          Expanded(
            child: _buildHighlightCard(
              title: context.t.macroGoals.historicalTotal,
              value: '$total',
              subtitle:
                  '${context.t.macroGoals.from_} ${sortedYears.isNotEmpty ? sortedYears.first : '-'}',
              icon: LucideIcons.target,
              color: const Color(0xFF6366F1),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildHighlightCard(
              title: context.t.macroGoals.globalSuccess,
              value: '$succ%',
              subtitle: '$comp ${context.t.macroGoals.completedGoals}',
              icon: LucideIcons.trophy,
              color: const Color(0xFF10B981),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: _buildHighlightCard(
              title: context.t.macroGoals.bestYear,
              value: bestYear != null ? '$bestYear' : 'N/A',
              subtitle: '$bestYearRate% ${context.t.macroGoals.completion}',
              icon: LucideIcons.calendar,
              color: const Color(0xFFD97706),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildHighlightCard(
              title: context.t.macroGoals.mostProductiveYear,
              value: mostProdYear != null ? '$mostProdYear' : 'N/A',
              subtitle: '$mostProdCount ${context.t.macroGoals.totalGoals}',
              icon: LucideIcons.activity,
              color: const Color(0xFF06B6D4),
            ),
          ),
        ],
      ),
      const SizedBox(height: 24),

      _buildGlobalYearProgressionCard(yearProgression),
      const SizedBox(height: 16),
      _buildCategoryRadarCard(
        stats['category_performance'] as List<dynamic>? ?? [],
      ),
      const SizedBox(height: 16),
      _buildGlobalTypeDistCard(
        stats['type_distribution'] as Map<String, dynamic>? ?? {},
      ),
      const SizedBox(height: 16),
      _buildQuarterSeasonalityCard(
        stats['seasonality'] as List<dynamic>? ?? [],
      ),
      const SizedBox(height: 16),
      _buildGlobalMonthlyHistCard(
        stats['monthly_history'] as List<dynamic>? ?? [],
      ),
      const SizedBox(height: 16),
      _buildGlobalInterestEvolutionCard(
        stats['interest_evolution'] as List<dynamic>? ?? [],
        categories,
      ),
      const SizedBox(height: 48),
    ];
  }

  // ─── Component Builders ───────────────────────────────────────────────────

  Widget _buildYearSelector(List<int> years) {
    final String displayLabel = _selectedYear == 'all'
        ? context.t.macroGoals.allYears
        : _selectedYear;

    return GestureDetector(
      onTap: () {
        ref.hapticLight();
        _showYearPicker(years);
      },
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: context.appColors.card.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: context.appColors.border.withValues(alpha: 0.5),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.calendar,
              size: 14,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Text(
              displayLabel,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.appColors.foreground,
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              LucideIcons.chevronDown,
              size: 14,
              color: context.appColors.mutedForeground,
            ),
          ],
        ),
      ),
    );
  }

  void _showYearPicker(List<int> years) {
    final settings = ref.read(settingsProvider);
    final isPro = settings.isPro;

    showEvolveSheet<void>(
      context: context,
      title: context.t.macroGoals.selectYearHeader,
      itemsBuilder: (sheetContext) => [
        EvolveListSection(
          children: [
            EvolveListRow(
              leading: EvolveIconTile(
                icon: LucideIcons.calendarRange,
                tint: context.appColors.mutedForeground,
              ),
              title: context.t.macroGoals.allYears,
              selected: _selectedYear == 'all',
              onTap: () {
                setState(() => _selectedYear = 'all');
                Navigator.pop(sheetContext);
              },
            ),
            ...years.map((y) {
              final isSel = _selectedYear == '$y';
              return EvolveListRow(
                leading: EvolveIconTile(
                  icon: LucideIcons.calendar,
                  tint: context.appColors.mutedForeground,
                ),
                title: '$y',
                titleColor: isPro ? null : context.appColors.mutedForeground,
                selected: isPro && isSel,
                trailing: isPro
                    ? null
                    : Icon(
                        LucideIcons.lock,
                        color: context.appColors.mutedForeground,
                        size: 14,
                      ),
                onTap: () {
                  if (!isPro) {
                    Navigator.pop(sheetContext);
                    ref.hapticHeavy();
                    ProFeaturesModal.show(context).then((_) {
                      if (mounted) {
                        setState(() => _selectedYear = 'all');
                      }
                    });
                  } else {
                    setState(() => _selectedYear = '$y');
                    Navigator.pop(sheetContext);
                  }
                },
              );
            }),
          ],
        ),
      ],
    );
  }

  Widget _buildHighlightCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
    bool fullWidth = false,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.2), width: 1.5),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withValues(alpha: 0.1), color.withValues(alpha: 0.02)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 10,
                    color: color.withValues(alpha: 0.8),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 12, color: color),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 24,
              color: context.appColors.foreground,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 11,
              color: context.appColors.mutedForeground,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiCard(
    String title,
    String value,
    IconData icon, {
    Color color = AppColors.foreground,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: context.appColors.card.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.appColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    color: context.appColors.mutedForeground,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(icon, size: 12, color: color),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 18,
              color: context.appColors.foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

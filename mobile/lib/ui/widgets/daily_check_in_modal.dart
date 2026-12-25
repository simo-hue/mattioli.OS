import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme.dart';
import '../kit/evolve_surface.dart';
import '../../core/haptics.dart';
import '../../providers/mood_provider.dart';
import '../kit/evolve_button.dart';
import '../kit/evolve_sheet.dart';
import '../../i18n/translations.g.dart';

class DailyCheckInModal extends ConsumerStatefulWidget {
  const DailyCheckInModal({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const DailyCheckInModal(),
    );
  }

  @override
  ConsumerState<DailyCheckInModal> createState() => _DailyCheckInModalState();
}

class _DailyCheckInModalState extends ConsumerState<DailyCheckInModal> {
  double _mood = 5.0;
  double _energy = 5.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final moods = ref.read(dailyMoodsProvider);
      final today = DateTime.now();
      final dateKey =
          '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
      final todayMood = moods[dateKey];
      if (todayMood != null) {
        setState(() {
          _mood = todayMood.moodScore.toDouble();
          _energy = todayMood.energyScore.toDouble();
        });
      }
    });
  }

  IconData get _moodIcon => switch (_mood.round()) {
    >= 9 => LucideIcons.laugh,
    >= 7 => LucideIcons.smile,
    >= 5 => LucideIcons.meh,
    >= 3 => LucideIcons.frown,
    _ => LucideIcons.annoyed,
  };

  IconData get _energyIcon => switch (_energy.round()) {
    >= 7 => LucideIcons.zap,
    >= 5 => LucideIcons.batteryMedium,
    >= 3 => LucideIcons.batteryLow,
    _ => LucideIcons.moon,
  };

  @override
  Widget build(BuildContext context) {
    final moods = ref.watch(dailyMoodsProvider);
    final today = DateTime.now();
    final dateKey =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final isFirstTime = !moods.containsKey(dateKey);
    final colors = context.appColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 20),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Center(child: EvolveGrabber()),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                child: Text(
                  context.t.habits.dailyCheckIn,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w500,
                    color: colors.foreground,
                    letterSpacing: -.8,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                context.t.habits.trackYourMoodAndEnergy,
                style: TextStyle(fontSize: 14, color: colors.mutedForeground),
              ),
              const SizedBox(height: 24),
              _buildSliderSection(
                label: context.t.habits.mood,
                icon: _moodIcon,
                value: _mood,
                onChanged: (val) => setState(() => _mood = val),
              ),
              const SizedBox(height: 16),
              _buildSliderSection(
                label: context.t.habits.energy,
                icon: _energyIcon,
                value: _energy,
                onChanged: (val) => setState(() => _energy = val),
              ),
              const SizedBox(height: 24),
              EvolveButton(
                label: isFirstTime
                    ? context.t.common.actions.save
                    : context.t.habits.update,
                haptic: EvolveButtonHaptic.success,
                onPressed: () async {
                  await ref
                      .read(dailyMoodsProvider.notifier)
                      .saveMood(DateTime.now(), _mood.round(), _energy.round());
                  if (!context.mounted) return;
                  Navigator.pop(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSliderSection({
    required String label,
    required IconData icon,
    required double value,
    required ValueChanged<double> onChanged,
  }) {
    final colors = context.appColors;
    final accent = context.signal;
    final numbers = MaterialLocalizations.of(context);
    String score(double v) =>
        '${numbers.formatDecimal(v.round())} / ${numbers.formatDecimal(10)}';
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      decoration: BoxDecoration(
        color: colors.background.withValues(alpha: .68),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          ExcludeSemantics(
            child: Row(
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: Icon(
                    icon,
                    key: ValueKey(icon),
                    size: 23,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 16,
                      color: colors.foreground,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  score(value),
                  style: TextStyle(
                    fontFeatures: const [FontFeature.tabularFigures()],
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ],
            ),
          ),
          Semantics(
            label: label,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: accent,
                inactiveTrackColor: colors.border,
                activeTickMarkColor: colors.background.withValues(alpha: .55),
                inactiveTickMarkColor: colors.mutedForeground,
                tickMarkShape: const RoundSliderTickMarkShape(
                  tickMarkRadius: 1,
                ),
                thumbColor: accent,
                overlayColor: accent.withValues(alpha: .1),
                trackHeight: 7,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
              ),
              child: Slider(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 22,
                ),
                value: value,
                min: 0,
                max: 10,
                divisions: 10,
                semanticFormatterCallback: score,
                onChanged: (v) {
                  onChanged(v);
                  ref.hapticAction();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

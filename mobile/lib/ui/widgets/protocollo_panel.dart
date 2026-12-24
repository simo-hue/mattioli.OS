import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme.dart';
import '../../core/data_mode.dart';
import '../../providers/mood_provider.dart';
import '../../providers/settings_provider.dart';
import '../screens/ai_chat_screen.dart';
import 'daily_check_in_modal.dart';
import 'habit_management_modal.dart';
import 'pro_features_modal.dart';
import '../../i18n/translations.g.dart';
import '../../core/haptics.dart';

void openCoach(BuildContext context, WidgetRef ref) {
  if (!ref.read(activeDataModeProvider).isPrivate &&
      !ref.read(settingsProvider).isPro) {
    ProFeaturesModal.show(context);
  } else {
    Navigator.push(context, AIChatScreen.route());
  }
}

/// Home's persistent shortcuts. Each button doubles as a tutorial target.
class ProtocolloPanel extends ConsumerWidget {
  final GlobalKey? checkInKey;
  final GlobalKey? aiChatKey;
  final GlobalKey? manageHabitsKey;

  const ProtocolloPanel({
    super.key,
    this.checkInKey,
    this.aiChatKey,
    this.manageHabitsKey,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Detect whether today's mood has been logged
    final moods = ref.watch(dailyMoodsProvider);
    final today = DateTime.now();
    final dateKey =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final hasLoggedToday = moods.containsKey(dateKey);

    final colors = context.appColors;
    return Material(
      color: colors.cardElevated,
      borderRadius: BorderRadius.circular(32),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          IconButton(
            key: manageHabitsKey,
            tooltip: context.t.common.habits,
            icon: const Icon(LucideIcons.plus, size: 22),
            onPressed: () {
              ref.hapticLight();
              HabitManagementModal.show(context);
            },
          ),
          Expanded(
            child: InkWell(
              key: checkInKey,
              onTap: () {
                ref.hapticLight();
                DailyCheckInModal.show(context);
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (hasLoggedToday) ...[
                      Icon(LucideIcons.check, size: 16, color: colors.success),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        context.t.habits.dailyCheckIn,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: colors.foreground,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            key: aiChatKey,
            tooltip: context.t.habits.aiChat,
            icon: Icon(
              LucideIcons.sparkles,
              size: 21,
              color: Theme.of(context).colorScheme.primary,
            ),
            onPressed: () {
              ref.hapticLight();
              openCoach(context, ref);
            },
          ),
        ],
      ),
    );
  }
}

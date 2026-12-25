import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme.dart';
import '../kit/evolve_header.dart';
import '../kit/evolve_surface.dart';
import '../../core/data_mode.dart';
import '../../providers/mood_provider.dart';
import '../../providers/settings_provider.dart';
import '../screens/ai_chat_screen.dart';
import 'daily_check_in_modal.dart';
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

/// One-tap actions on Today and Calendar, flanking the centered app mark.
class ProtocolloPanel extends ConsumerWidget {
  final GlobalKey? checkInKey;
  final GlobalKey? aiChatKey;

  const ProtocolloPanel({super.key, this.checkInKey, this.aiChatKey});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Detect whether today's mood has been logged
    final moods = ref.watch(dailyMoodsProvider);
    final today = DateTime.now();
    final dateKey =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final hasLoggedToday = moods.containsKey(dateKey);

    Widget shortcut(Key? key, IconData icon, String label, VoidCallback onTap) {
      return IconButton(
        key: key,
        tooltip: label,
        style: IconButton.styleFrom(
          minimumSize: const Size.square(48),
          foregroundColor: icon == LucideIcons.circleCheck
              ? context.signal
              : context.appColors.foreground,
        ),
        onPressed: () {
          ref.hapticLight();
          onTap();
        },
        icon: Icon(icon, size: 21),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Semantics(
          value: hasLoggedToday ? context.t.common.completed : null,
          child: shortcut(
            checkInKey,
            hasLoggedToday ? LucideIcons.circleCheck : LucideIcons.heartPulse,
            context.t.habits.dailyCheckIn,
            () => DailyCheckInModal.show(context),
          ),
        ),
        const EvolveMark(),
        shortcut(
          aiChatKey,
          LucideIcons.messageCircleMore,
          context.t.habits.aiChat,
          () => openCoach(context, ref),
        ),
      ],
    );
  }
}

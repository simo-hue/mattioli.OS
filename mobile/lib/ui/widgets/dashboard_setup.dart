import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_logger.dart';
import '../../core/data_mode.dart';
import '../../core/haptics.dart';
import '../../core/theme.dart';
import '../../i18n/translations.g.dart';
import '../../providers/auth_provider.dart';
import '../../providers/user_provider.dart';
import '../kit/evolve_toast.dart';

/// Both tours must wait for the private profile to load and have a name.
mixin DashboardSetup<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool isNameDialogOpen = false;

  Future<bool> ensureProfileNameReady() async {
    final authState = ref.read(authProvider);
    if (!authState.canAccessApp) {
      return false;
    }

    if (authState.dataMode != AppDataMode.private) {
      return true;
    }

    final userProfile = await ref
        .read(userProfileProvider.notifier)
        .loadPrivateProfile();
    if (!mounted) return false;

    final shouldPrompt = shouldPromptForStartupName(
      authState: authState,
      userProfile: userProfile,
    );
    if (!shouldPrompt) {
      return true;
    }

    if (isNameDialogOpen) return false;
    isNameDialogOpen = true;
    try {
      return await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (context) => _NamePromptDialog(
              onSave: (name) async {
                try {
                  await ref
                      .read(userProfileProvider.notifier)
                      .updatePrivateProfile(fullName: name);
                  return true;
                } catch (error, stack) {
                  AppLogger.error(
                    '[Profile] Private profile name update error',
                    error,
                    stack,
                  );
                  return false;
                }
              },
            ),
          ) ??
          false;
    } finally {
      isNameDialogOpen = false;
    }
  }
}

class _NamePromptDialog extends ConsumerStatefulWidget {
  const _NamePromptDialog({required this.onSave});

  final Future<bool> Function(String name) onSave;

  @override
  ConsumerState<_NamePromptDialog> createState() => _NamePromptDialogState();
}

class _NamePromptDialogState extends ConsumerState<_NamePromptDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    final name = _controller.text.trim();
    if (name.isEmpty) return;

    ref.hapticMedium();
    final success = await widget.onSave(name);
    if (!mounted) return;

    if (success) {
      Navigator.pop(context, true);
      return;
    }

    showEvolveToast(
      context,
      message: context.t.habits.errorSavingPleaseTryAgain,
      kind: EvolveToastKind.error,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: context.appColors.card.withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: context.appColors.border.withValues(alpha: 0.5),
                width: 1.5,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Icon
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.person_outline,
                    size: 32,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 24),

                Text(
                  context.t.habits.welcomeToEvolve,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: context.appColors.foreground,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  context.t.habits.toStartWhatShouldWeCall,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    color: context.appColors.mutedForeground,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 24),

                TextField(
                  controller: _controller,
                  decoration: InputDecoration(
                    labelText: context.t.habits.yourName,
                    labelStyle: TextStyle(
                      color: context.appColors.mutedForeground,
                      fontSize: 14,
                    ),
                    floatingLabelStyle: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    filled: true,
                    fillColor: context.appColors.background.withValues(
                      alpha: 0.5,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: context.appColors.border.withValues(alpha: 0.5),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: Theme.of(context).colorScheme.primary,
                        width: 1.5,
                      ),
                    ),
                  ),
                  style: TextStyle(
                    color: context.appColors.foreground,
                    fontFamily: 'Inter',
                  ),
                ),
                const SizedBox(height: 24),

                // Action Button
                GestureDetector(
                  onTap: _handleSubmit,
                  child: Container(
                    width: double.infinity,
                    height: 54,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: Text(
                        context.t.habits.startNow,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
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

class HomeTabWrapper extends StatefulWidget {
  final Widget child;
  const HomeTabWrapper({super.key, required this.child});

  @override
  State<HomeTabWrapper> createState() => _HomeTabWrapperState();
}

class _HomeTabWrapperState extends State<HomeTabWrapper>
    with AutomaticKeepAliveClientMixin {
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }

  @override
  bool get wantKeepAlive => true;
}

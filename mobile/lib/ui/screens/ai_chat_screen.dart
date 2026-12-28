import 'dart:async';
import '../../core/time_formatting.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme.dart';
import '../kit/evolve_header.dart';
import '../kit/evolve_surface.dart';
import '../../core/coach_consent.dart';
import '../../core/coach_endpoint.dart';
import '../../core/coach_prompts.dart';
import '../../core/streak_utils.dart';
import '../../core/openrouter_service.dart';
import '../../core/app_logger.dart';
import '../../core/data_mode.dart';
import '../../core/rtl.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;

import '../../models/macro_goal.dart';
import '../../models/chat_message.dart';
import '../../providers/goal_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/macro_goals_provider.dart';
import '../../providers/user_provider.dart';
import '../../i18n/translations.g.dart';
import '../kit/evolve_dialog.dart';
import '../kit/evolve_toast.dart';
import '../kit/evolve_sheet.dart';
import '../kit/evolve_switch.dart';
import '../../core/haptics.dart';
import 'app_settings_screen.dart';
import 'subscription_screen.dart';
import '../widgets/pro_features_modal.dart';
import '../kit/evolve_route.dart';
import '../../core/calendar_days.dart';

class AIChatScreen extends ConsumerStatefulWidget {
  const AIChatScreen({super.key});

  /// Test seam for the coach's token stream. Production never reassigns this;
  /// the real call needs the network and either the Supabase session or the
  /// user's Keychain key, so a widget test that has to drive tokens one at a
  /// time swaps it (and restores it).
  @visibleForTesting
  static Stream<String> Function(
    List<ChatMessage> history, {
    String? systemPrompt,
    CoachEndpoint? endpoint,
  })
  streamFactory = OpenRouterService.generateStreamResponse;

  static Route route() => evolveRoute((context) => const AIChatScreen());

  @override
  ConsumerState<AIChatScreen> createState() => _AIChatScreenState();
}

class _AIChatScreenState extends ConsumerState<AIChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<ChatMessage> _messages = [];
  bool _isTyping = false;
  bool _showPrompts = true;
  StreamSubscription<String>? _responseSub;
  bool _shareHabits = true;
  bool _shareGoals = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Seed the greeting here rather than in initState: it reads `context.t`
    // (the slang translations InheritedWidget) and inherited-widget lookups are
    // illegal during initState. Guarded so a later dependency change
    // (theme/locale) never re-seeds an already-populated conversation.
    if (_messages.isEmpty) _addInitialMessages();
  }

  void _addInitialMessages() {
    _messages.add(
      ChatMessage(
        text: context.t.tutorial.helloIMYourDisciplineCoach,
        isUser: false,
        timestamp: DateTime.now().subtract(const Duration(minutes: 1)),
      ),
    );
  }

  void _showSettingsDialog() {
    showEvolveFormSheet<void>(
      context: context,
      title: context.t.tutorial.aiContextTitle,
      trailing: EvolveTextAction(
        label: context.t.common.actions.done,
        emphasized: true,
        onPressed: () => Navigator.pop(context),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      context.t.tutorial.aiContextDesc,
                      style: TextStyle(
                        fontSize: 13,
                        color: context.appColors.mutedForeground,
                      ),
                    ),
                  ),
                  EvolveListSection(
                    children: [
                      EvolveSwitchRow(
                        title: context.t.ai.dailyHabits,
                        subtitle: context.t.ai.todayCompletion,
                        value: _shareHabits,
                        onChanged: (val) {
                          setSheetState(() {});
                          setState(() => _shareHabits = val);
                        },
                      ),
                      EvolveSwitchRow(
                        title: context.t.ai.macroGoals,
                        subtitle: context.t.ai.activeCompletedGoals,
                        value: _shareGoals,
                        onChanged: (val) {
                          setSheetState(() {});
                          setState(() => _shareGoals = val);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  /// Drops any in-flight response. `cancel()` stops event delivery at once, so
  /// callers never need to await it; awaiting it would also block on the
  /// generator's `finally`, which is where the HTTP client is closed.
  void _cancelResponseStream() {
    final sub = _responseSub;
    _responseSub = null;
    if (sub != null) unawaited(sub.cancel());
  }

  @override
  void dispose() {
    // Without this the SSE stream outlives the screen: the generator's
    // `finally { client.close(); }` only runs on completion or cancellation.
    _cancelResponseStream();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage(String text) async {
    if (text.trim().isEmpty) return;

    // Resolved FIRST, because which third party receives this decides which
    // permission we need for it. Resolving reads the Keychain and the session;
    // it transmits nothing, so this still happens strictly before the send —
    // which is what Guideline 5.1.2(i) requires of the consent below.
    //
    // The read can throw: a rotated Keychain access-group prefix locks the item
    // out, and `.future` rethrows it. It MUST NOT escape — this used to run
    // AFTER the user's bubble and the empty assistant bubble were already in
    // the list with `_isTyping` true, so a throw left the chat typing forever
    // at a reply that was never coming. An unresolvable endpoint is no endpoint.
    CoachEndpoint? endpoint;
    try {
      endpoint = await ref.read(coachEndpointProvider.future);
    } catch (error, stack) {
      AppLogger.error('[AIChatScreen] Coach endpoint unresolved', error, stack);
      endpoint = null;
    }
    if (!mounted) return;
    // Nothing to send to. The setup card replaces the composer in this state,
    // so this is the belt-and-braces path (`onSubmitted` is not gated).
    if (endpoint == null) return;

    if (!await _ensureCoachConsent(endpoint.mode)) return;
    if (!mounted) return;

    // A previous response can still be streaming — `_isTyping` flips false on
    // its first token, and `onSubmitted` isn't gated at all — and its listener
    // writes to an index captured from the list we are about to grow. Drop it
    // before touching `_messages`.
    _cancelResponseStream();

    ref.hapticMedium();

    setState(() {
      _messages.add(
        ChatMessage(text: text, isUser: true, timestamp: DateTime.now()),
      );
      _isTyping = true;
    });

    _controller.clear();
    _scrollToBottom();

    // Chiamata all'API di Open Router in streaming
    final assistantMessageIndex = _messages.length;
    setState(() {
      _messages.add(
        ChatMessage(text: "", isUser: false, timestamp: DateTime.now()),
      );
    });

    // `endpoint` was resolved at the top of this method, per send rather than
    // once per screen: it depends on the Pro entitlement and on there being a
    // live session, both of which can change while the chat is open.
    final stream = AIChatScreen.streamFactory(
      _messages.sublist(0, assistantMessageIndex),
      systemPrompt: _getSystemPrompt(),
      endpoint: endpoint,
    );

    bool receivedFirstToken = false;

    _responseSub = stream.listen(
      (chunk) {
        if (!mounted) return;
        // Backstop: an event that outlives the list it was indexed against
        // would throw from inside onData, which Dart routes to the zone's
        // uncaught handler (never to `onError` below) — one global error modal
        // per remaining chunk.
        if (assistantMessageIndex >= _messages.length) return;
        if (!receivedFirstToken && chunk.trim().isNotEmpty) {
          receivedFirstToken = true;
          ref.hapticLight();
          setState(() {
            _isTyping = false;
          });
        }

        setState(() {
          _messages[assistantMessageIndex] = ChatMessage(
            text: '${_messages[assistantMessageIndex].text}$chunk',
            isUser: false,
            timestamp: _messages[assistantMessageIndex].timestamp,
          );
        });
        _scrollToBottom();
      },
      onError: (e, stack) {
        _responseSub = null;
        if (!mounted) return;
        if (assistantMessageIndex >= _messages.length) return;

        // not_subscribed: the server says this user is not Pro. Remove the
        // empty assistant bubble and show the paywall instead of a cryptic text
        // message. This is the defense-in-depth layer — the primary gate is at
        // the tile level in protocollo_panel.dart.
        if (e is CoachNotSubscribedException) {
          setState(() {
            _isTyping = false;
            // Remove the empty assistant bubble that was added for the reply.
            if (assistantMessageIndex < _messages.length) {
              _messages.removeAt(assistantMessageIndex);
            }
          });
          ProFeaturesModal.show(context);
          return;
        }

        AppLogger.error('[AIChatScreen] Errore stream listener', e, stack);

        setState(() {
          _isTyping = false;
          _messages[assistantMessageIndex] = ChatMessage(
            text:
                '${_messages[assistantMessageIndex].text}\n\n${context.t.ai.streamingError}',
            isUser: false,
            timestamp: _messages[assistantMessageIndex].timestamp,
          );
        });
        _scrollToBottom();

        // Avvisa l'utente in modo esplicito
        showEvolveToast(
          context,
          message: context.t.ai.connectionIssues,
          kind: EvolveToastKind.error,
        );
      },

      onDone: () {
        _responseSub = null;
        if (!mounted) return;
        if (_isTyping) {
          setState(() {
            _isTyping = false;
          });
        }
      },
    );
  }

  /// Explicit consent to send this conversation to a third party, for the mode
  /// it is actually going out through — App Store Guideline 5.1.2(i).
  ///
  /// This used to be `_ensurePrivateAiConsent`, and its first line returned true
  /// for anyone not in Private mode. So the ONLY users ever asked were the ones
  /// whose data was least at risk, and every cloud user's message went to a
  /// third party having been asked nothing. Private mode was never the case that
  /// needed the permission; it was just the case someone remembered.
  ///
  /// Asked per [CoachMode], because the recipients differ and consent to one is
  /// not consent to the other — see [CoachDisclosure].
  Future<bool> _ensureCoachConsent(CoachMode mode) async {
    final disclosure = disclosureFor(mode);
    final store = ref.read(coachConsentStoreProvider);
    if (await store.has(disclosure)) return true;
    if (!mounted) return false;

    final isPrivate = ref.read(activeDataModeProvider).isPrivate;
    final consent = context.t.ai.consent;
    final body = switch (disclosure) {
      CoachDisclosure.standard => consent.standardBody,
      CoachDisclosure.byok => consent.byokBody,
    };

    final accepted = await showEvolveConfirm(
      context: context,
      title: switch (disclosure) {
        CoachDisclosure.standard => consent.standardTitle,
        CoachDisclosure.byok => consent.byokTitle,
      },
      // Private mode's own reassurance, kept: the recipient disclosure is the
      // same either way, but "your database stays here" is only true there.
      message: isPrivate ? '$body\n\n${consent.privateNote}' : body,
      confirmLabel: consent.allow,
      cancelLabel: consent.decline,
      ref: ref,
    );

    // Recorded ONLY on an affirmative tap. Dismissing the barrier resolves to
    // false, which is a refusal, not a deferral to be quietly treated as yes.
    if (accepted) {
      await store.grant(disclosure);
      ref.invalidate(hasAnyCoachConsentProvider);
      return true;
    }
    return false;
  }

  String _getSystemPrompt() {
    final goals = ref.read(macroGoalsProvider).goals;
    final habits = ref.read(goalsProvider);
    final habitLogs = ref.read(habitLogsProvider);
    final userName =
        ref.read(userProfileProvider).firstName ??
        context.t.ai.prompts.defaultUserName;

    final activeGoals = goals
        .where((g) => g.status == GoalStatus.active)
        .toList();
    final completedGoals = goals
        .where((g) => g.status == GoalStatus.completed)
        .length;
    final todayKey = _todayKey();
    final todayLogs = habitLogs[todayKey] ?? {};
    final todayDone = todayLogs.values.where((s) => s == 'done').length;
    final todayTotal = habits
        .where((h) => h.isScheduledOn(DateTime.now()))
        .length;

    final goalsList = activeGoals.isNotEmpty
        ? activeGoals.map((g) => '  • ${g.title}').join('\n')
        : '  • ${context.t.ai.prompts.noActiveGoals}';

    final contextBlock = StringBuffer()
      ..writeln(context.t.ai.prompts.contextHeader)
      ..writeln(context.t.ai.prompts.userName(userName: userName));

    if (_shareGoals) {
      contextBlock
        ..writeln(context.t.ai.prompts.activeGoals(count: activeGoals.length))
        ..writeln(goalsList)
        ..writeln(context.t.ai.prompts.completedGoals(count: completedGoals));
    }

    if (_shareHabits) {
      contextBlock.writeln(
        context.t.ai.prompts.habitsToday(
          completed: todayDone,
          total: todayTotal,
        ),
      );
    }

    return context.t.ai.prompts.coachSystemPrompt(
      userName: userName,
      contextBlock: contextBlock.toString(),
    );
  }

  /// Live facts for the coach-prompt selector: the weakest habit so far this
  /// week, the week's momentum, the best streak, plus goal/empty state —
  /// respecting the share toggles so a hidden dimension never leaks into a chip.
  /// Mirrors the desktop computation; selection is delegated to the pure,
  /// testable [buildCoachPrompts].
  CoachPromptFacts _coachFacts() {
    final now = DateTime.now();
    final habits = ref.read(goalsProvider);
    final activeGoals = ref
        .read(macroGoalsProvider)
        .goals
        .where((g) => g.status == GoalStatus.active)
        .toList();
    final logs = ref.read(habitLogsProvider);

    String key(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final monday = shiftDays(
      DateTime(now.year, now.month, now.day),
      -(now.weekday - 1),
    );

    // Single pass: the weakest scheduled habit (lowest completion so far this
    // week, with at least one miss) and the longest current streak.
    ({String title, int done, int scheduled})? weakest;
    var weakestRate = 2.0;
    var bestDays = 0;
    String? bestTitle;
    for (final h in habits) {
      var done = 0;
      var scheduled = 0;
      for (var i = 0; i < now.weekday; i++) {
        final day = shiftDays(monday, i);
        if (!h.isScheduledOn(day)) continue;
        scheduled++;
        if (logs[key(day)]?[h.id] == 'done') done++;
      }
      if (scheduled > 0 && done < scheduled && done / scheduled < weakestRate) {
        weakest = (title: h.title, done: done, scheduled: scheduled);
        weakestRate = done / scheduled;
      }
      final streak = computeStreak(
        habitId: h.id,
        date: now,
        logs: logs,
        startDate: h.startDate,
        frequencyDays: h.frequencyDays,
      );
      if (streak > bestDays) {
        bestDays = streak;
        bestTitle = h.title;
      }
    }

    // Full-week completion rate over all 7 days (mirrors the desktop snapshot
    // getter) so this-vs-last-week momentum is measured identically.
    double weekRate(DateTime anchor) {
      final mon = shiftDays(
        DateTime(anchor.year, anchor.month, anchor.day),
        -(anchor.weekday - 1),
      );
      var d = 0;
      var tot = 0;
      for (var i = 0; i < 7; i++) {
        final date = shiftDays(mon, i);
        for (final h in habits) {
          if (!h.isScheduledOn(date)) continue;
          tot++;
          if (logs[key(date)]?[h.id] == 'done') d++;
        }
      }
      return tot == 0 ? 0 : d / tot;
    }

    final thisRate = weekRate(now);
    final thisPct = (thisRate * 100).round();
    final lastPct = (weekRate(shiftDays(now, -7)) * 100).round();
    final hasHistory = habits.isNotEmpty && (thisPct > 0 || lastPct > 0);
    final allGreen = habits.isNotEmpty && thisRate >= 0.999;

    return CoachPromptFacts(
      shareHabits: _shareHabits,
      shareGoals: _shareGoals,
      weakestHabit: _shareHabits ? weakest : null,
      momentum: (_shareHabits && hasHistory)
          ? (thisPct: thisPct, lastPct: lastPct)
          : null,
      bestStreak: (_shareHabits && bestDays >= 7 && bestTitle != null)
          ? (title: bestTitle, days: bestDays)
          : null,
      topGoalTitle: (_shareGoals && activeGoals.isNotEmpty)
          ? activeGoals.first.title
          : null,
      habitCount: _shareHabits ? habits.length : 0,
      activeGoalCount: _shareGoals ? activeGoals.length : 0,
      allGreen: _shareHabits && allGreen,
      isEmpty: activeGoals.isEmpty && habits.isEmpty,
      rotation: _messages.length,
    );
  }

  /// Up to four data-personalized starter prompts for the current state.
  List<CoachPrompt> _coachPrompts() => buildCoachPrompts(_coachFacts());

  String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  /// Setup state: no transport resolves yet, so this card replaces the composer.
  ///
  /// Its action opens a SCREEN — the paywall or Settings, by mode — never a
  /// network call, so there is still no button here that can fail (Guideline
  /// 2.1). It used to always open Settings, which in account mode is a screen
  /// with no purchase route at all.
  ///
  /// Names the ONE way to get a working coach in this mode, and they differ.
  /// Account mode: Evolve Pro, run on our key — bringing your own is not
  /// offered there (`resolveCoachMode`), so the copy must not imply it can be.
  /// Private mode: the user's own OpenRouter key, which is the only transport
  /// that exists without an account — and offering a subscription there would
  /// put monetization UI in the mode that promises none.
  Widget _buildApiKeySetupCard(AppColorsExtension colors) {
    final canUseStandard = ref.watch(canUseStandardCoachProvider);
    // NOT `canUseStandard` alone for the paywall branch. That is `!isPrivate`,
    // which answers "could this user ever reach Standard mode" — not "do they
    // still need to buy it". `resolveCoachMode` returns null for
    // `isPro && !hasSession` too, and its own comment names that state: a Pro
    // user mid sign-in or token refresh. Branching on the mode alone offered a
    // paying subscriber, whose session had merely lapsed, a button reading
    // "Upgrade to Pro" that opened the paywall for the thing they already own.
    final needsSubscription =
        canUseStandard && !ref.watch(settingsProvider).isPro;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: context.panel(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(
                    LucideIcons.keyRound,
                    size: 24,
                    color: context.signal,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    canUseStandard
                        ? context.t.ai.apiKey.setupTitle
                        : context.t.ai.coachModes.byokName,
                    style: TextStyle(
                      color: colors.foreground,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              canUseStandard
                  ? context.t.ai.apiKey.setupBody
                  : context.t.ai.apiKey.setupBodyPrivate,
              style: TextStyle(
                color: colors.mutedForeground,
                fontSize: 13,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  ref.hapticLight();
                  // WHERE the missing thing actually is, which differs by mode.
                  //
                  // This always opened Settings. In account mode that is a dead
                  // end: `app_settings_screen.dart` contains no navigation at
                  // all, and its only subscription item opens Apple's external
                  // manage-subscriptions page — so a user told the coach comes
                  // with Evolve Pro was sent to a screen that cannot sell it.
                  // The paywall is reachable from Profile, the habit sheet and
                  // the Pro modal, but not from here.
                  //
                  // Private mode keeps Settings: the BYOK key row lives there,
                  // and there is no subscription in that mode to offer.
                  Navigator.push(
                    context,
                    needsSubscription
                        ? SubscriptionScreen.route()
                        : AppSettingsScreen.route(),
                  );
                },
                child: Text(
                  needsSubscription
                      ? context.t.profile.upgradeToPro
                      : context.t.ai.apiKey.setupAction,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final use24h = ref.watch(settingsProvider.select((s) => s.timeFormat24h));
    final colors = context.appColors;
    final userProfile = ref.watch(userProfileProvider);
    // Setup is needed only when NEITHER transport is available: no Pro
    // subscription to fund Standard mode, and no OpenRouter key of your own.
    // This used to key off the key alone, which after the 3.1.1 rework would
    // have told a paying subscriber to go and fetch an API key they do not need.
    // A failed Keychain read resolves to null and counts as "no key" — either
    // way there is nothing to authenticate with, so offer setup rather than a
    // composer whose every send would fail.
    final endpointState = ref.watch(coachEndpointProvider);
    final needsSetup =
        !endpointState.isLoading && endpointState.asData?.value == null;

    final showIntro =
        _messages.length == 1 &&
        MediaQuery.viewInsetsOf(context).bottom == 0 &&
        MediaQuery.sizeOf(context).height > 620 &&
        MediaQuery.textScalerOf(context).scale(14) < 22;
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        titleSpacing: 0,
        title: colors.isClassic
            ? Row(
                children: [
                  // AI Avatar with gradient ring
                  Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [
                          Color(0xFF8B5CF6),
                          Color(0xFF6366F1),
                          Color(0xFF3B82F6),
                        ],
                      ),
                    ),
                    padding: const EdgeInsets.all(2),
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colors.background,
                      ),
                      child: Icon(
                        LucideIcons.sparkles,
                        size: 16,
                        color: colors.foreground,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.t.ai.coach,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: Color(0xFF26C252),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                "${context.t.ai.onlineFor} ${userProfile.displayName}",
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w400,
                                  color: colors.mutedForeground,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(context.t.ai.coach),
                  Text(
                    "${context.t.ai.onlineFor} ${userProfile.displayName}",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: colors.mutedForeground,
                    ),
                  ),
                ],
              ),
        actions: [
          if (_messages.length > 1)
            IconButton(
              icon: Icon(
                LucideIcons.trash2,
                size: 18,
                color: colors.mutedForeground,
              ),
              onPressed: () async {
                ref.hapticLight();
                final confirmed = await showEvolveConfirm(
                  context: context,
                  title: context.t.tutorial.deleteChat,
                  message: context.t.tutorial.areYouSureYouWantTo,
                  confirmLabel: context.t.common.actions.delete,
                  cancelLabel: context.t.tutorial.cancel,
                  isDestructive: true,
                  ref: ref,
                );
                if (confirmed) {
                  // The trash button is live for the whole streaming window, so
                  // the reply being cleared may still be arriving. Cancelling
                  // means no onDone, hence the explicit `_isTyping` reset.
                  _cancelResponseStream();
                  setState(() {
                    _isTyping = false;
                    _messages.clear();
                    _addInitialMessages();
                  });
                }
              },

              tooltip: context.t.ai.newChat,
            ),
          IconButton(
            icon: Icon(
              LucideIcons.settings,
              size: 18,
              color: colors.mutedForeground,
            ),
            onPressed: _showSettingsDialog,
            tooltip: context.t.ai.contextSettings,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Keep the introduction clear of the keyboard and message stream.
            if (showIntro && !colors.isClassic)
              EvolveHeader(
                title: context.t.tutorial.virtualCoach,
                shape: FieldShape.pulse,
                action: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: FractionallySizedBox(
                    widthFactor: .68,
                    child: Text(
                      context.t.tutorial.readyToHelpYouStayDisciplined,
                      style: TextStyle(
                        color: colors.foreground,
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                  ),
                ),
              ),
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.all(16),
                itemCount: _messages.length + (_isTyping ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == _messages.length) {
                    return _buildTypingIndicator(colors);
                  }
                  final message = _messages[index];
                  final isStreaming =
                      !message.isUser &&
                      index == _messages.length - 1 &&
                      _responseSub != null;
                  return _FadeInSlide(
                    key: ValueKey(message.timestamp.millisecondsSinceEpoch),
                    child: _buildMessageBubble(
                      message,
                      colors,
                      use24h: use24h,
                      isStreaming: isStreaming,
                    ),
                  );
                },
              ),
            ),

            if (showIntro && colors.isClassic)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: AppTheme.glassCardDecoration(context, radius: 16),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [Color(0xFF8B5CF6), Color(0xFF6366F1)],
                          ),
                        ),
                        child: const Icon(
                          LucideIcons.sparkles,
                          size: 20,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.t.tutorial.virtualCoach,
                              style: TextStyle(
                                color: colors.foreground,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              context.t.tutorial.readyToHelpYouStayDisciplined,
                              style: TextStyle(
                                color: colors.mutedForeground,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // With no transport there is nothing to send to: the setup card
            // replaces the suggestions + composer entirely.
            if (needsSetup)
              Flexible(
                child: SingleChildScrollView(
                  child: _buildApiKeySetupCard(colors),
                ),
              )
            else ...[
              // Suggestions stay scrollable when the keyboard reduces the viewport.
              Flexible(
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _showPrompts = !_showPrompts;
                            });
                            ref.hapticLight();
                          },
                          child: Row(
                            children: [
                              Text(
                                context.t.tutorial.suggestions,
                                style: TextStyle(
                                  color: colors.mutedForeground,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                _showPrompts
                                    ? LucideIcons.chevronDown
                                    : directionalIcon(
                                        context,
                                        LucideIcons.chevronRight,
                                        LucideIcons.chevronLeft,
                                      ),
                                size: 14,
                                color: colors.mutedForeground,
                              ),
                            ],
                          ),
                        ),
                        if (_showPrompts) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _coachPrompts()
                                .map((p) => _buildSuggestedPrompt(p, colors))
                                .toList(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              Container(
                margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                padding: const EdgeInsets.all(4),
                decoration: context.panel(radius: 28),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        style: TextStyle(color: colors.foreground),
                        decoration: InputDecoration(
                          hintText: context.t.ai.ask,
                          hintStyle: TextStyle(color: colors.mutedForeground),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                        ),
                        onSubmitted: _sendMessage,
                      ),
                    ),
                    GestureDetector(
                      onTap: (_isTyping || (!_shareHabits && !_shareGoals))
                          ? null
                          : () => _sendMessage(_controller.text),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: (_isTyping || (!_shareHabits && !_shareGoals))
                              ? colors.muted
                              : Theme.of(context).colorScheme.primary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          LucideIcons.arrowUp,
                          size: 20,
                          color: (_isTyping || (!_shareHabits && !_shareGoals))
                              ? colors.mutedForeground
                              : Theme.of(context).colorScheme.onPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestedPrompt(CoachPrompt prompt, AppColorsExtension colors) {
    return GestureDetector(
      onTap: () {
        ref.hapticLight();

        // The chip shows [prompt.label] (with its emoji) but sends the engineered
        // [prompt.payload] — real numbers + a request for an actionable answer.
        if (!_shareHabits && !_shareGoals) {
          setState(() {
            _messages.add(
              ChatMessage(
                text: prompt.payload,
                isUser: true,
                timestamp: DateTime.now(),
              ),
            );
            _messages.add(
              ChatMessage(
                text: context.t.tutorial.pleaseSelectAtLeastOneContext,
                isUser: false,
                timestamp: DateTime.now().add(
                  const Duration(milliseconds: 100),
                ),
              ),
            );
          });
          Future.delayed(const Duration(milliseconds: 200), () {
            if (mounted) {
              _scrollController.animateTo(
                _scrollController.position.maxScrollExtent,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
              );
            }
          });
          return;
        }
        _sendMessage(prompt.payload);
      },

      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: context.panel(radius: 20),
        child: Text(
          prompt.label,
          style: TextStyle(
            color: colors.foreground,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildMessageBubble(
    ChatMessage message,
    AppColorsExtension colors, {
    required bool use24h,
    bool isStreaming = false,
  }) {
    final isUser = message.isUser;
    final classic = colors.isClassic;
    final ink = classic && isUser ? Colors.white : colors.foreground;
    final bubble = GestureDetector(
      onLongPress: () {
        Clipboard.setData(ClipboardData(text: message.text));
        showEvolveToast(context, message: context.t.tutorial.messageCopied);
        ref.hapticLight();
      },
      child: Container(
        padding: classic || isUser
            ? const EdgeInsets.symmetric(horizontal: 16, vertical: 12)
            : const EdgeInsets.symmetric(vertical: 8),
        constraints: BoxConstraints(
          maxWidth:
              MediaQuery.sizeOf(context).width *
              (classic
                  ? .75
                  : isUser
                  ? 0.81
                  : 1),
        ),
        decoration: classic
            ? BoxDecoration(
                color: isUser ? null : colors.card.withValues(alpha: 0.8),
                gradient: isUser
                    ? const LinearGradient(
                        colors: [Color(0xFF8B5CF6), Color(0xFF6366F1)],
                      )
                    : null,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(isUser ? 18 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 18),
                ),
                border: isUser ? null : Border.all(color: colors.borderSubtle),
              )
            : BoxDecoration(
                color: isUser ? context.signal.withValues(alpha: .13) : null,
                borderRadius: BorderRadius.circular(22),
              ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MarkdownBody(
              data: isStreaming ? '${message.text}%%CURSOR%%' : message.text,
              extensionSet: md.ExtensionSet(
                md.ExtensionSet.gitHubFlavored.blockSyntaxes,
                [
                  md.EmojiSyntax(),
                  ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
                  _CursorSyntax(),
                ],
              ),
              builders: {'cursor': _CursorBuilder()},
              styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context))
                  .copyWith(
                    p: TextStyle(
                      color: ink,
                      fontSize: classic ? 14 : 16,
                      height: classic ? 1.4 : 1.5,
                    ),
                    strong: TextStyle(color: ink, fontWeight: FontWeight.bold),
                    listBullet: TextStyle(color: ink),
                  ),
            ),

            const SizedBox(height: 4),
            Text(
              AppTimeFormatting.formatTimeOfDay(
                TimeOfDay.fromDateTime(message.timestamp),
                use24hFormat: use24h,
              ),
              style: TextStyle(
                color: classic && isUser
                    ? Colors.white70
                    : colors.mutedForeground,
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );

    if (isUser) {
      return Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: bubble,
        ),
      );
    }

    if (!classic) {
      return Padding(padding: const EdgeInsets.only(bottom: 16), child: bubble);
    }
    // AI message with avatar
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            width: 28,
            height: 28,
            margin: const EdgeInsetsDirectional.only(end: 8),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [Color(0xFF8B5CF6), Color(0xFF3B82F6)],
              ),
            ),
            child: const Icon(
              LucideIcons.sparkles,
              size: 13,
              color: Colors.white,
            ),
          ),
          Flexible(child: bubble),
        ],
      ),
    );
  }

  Widget _buildTypingIndicator(AppColorsExtension colors) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: colors.card.withValues(alpha: 0.8),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(16),
          ),
          border: Border.all(color: colors.borderSubtle),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(
            3,
            (i) => _BouncingDot(delay: i * 200, color: colors.mutedForeground),
          ),
        ),
      ),
    );
  }
}

/// Animated bouncing dot for the typing indicator
class _BouncingDot extends StatefulWidget {
  final int delay;
  final Color color;
  const _BouncingDot({required this.delay, required this.color});

  @override
  State<_BouncingDot> createState() => _BouncingDotState();
}

class _BouncingDotState extends State<_BouncingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _anim = Tween(
      begin: 0.0,
      end: -6.0,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
    Future.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) {
        _ctrl.repeat(reverse: true);
      }
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, child) =>
          Transform.translate(offset: Offset(0, _anim.value), child: child),
      child: Container(
        width: 7,
        height: 7,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
      ),
    );
  }
}

/// Animated wrapper for message entrance
class _FadeInSlide extends StatefulWidget {
  final Widget child;

  const _FadeInSlide({super.key, required this.child});

  @override
  State<_FadeInSlide> createState() => _FadeInSlideState();
}

class _FadeInSlideState extends State<_FadeInSlide>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeIn));
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(position: _slideAnimation, child: widget.child),
    );
  }
}

class _CursorSyntax extends md.InlineSyntax {
  _CursorSyntax() : super(r'%%CURSOR%%');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.empty('cursor'));
    return true;
  }
}

class _CursorBuilder extends MarkdownElementBuilder {
  @override
  Widget visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    return const _StreamingCaret();
  }
}

class _StreamingCaret extends StatefulWidget {
  const _StreamingCaret();

  @override
  State<_StreamingCaret> createState() => _StreamingCaretState();
}

class _StreamingCaretState extends State<_StreamingCaret>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1060),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final bar = Container(
      width: 2,
      height: 14,
      decoration: BoxDecoration(
        color: colors.foreground.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(1),
      ),
    );
    if (MediaQuery.of(context).disableAnimations) {
      if (_controller.isAnimating) _controller.stop();
      return bar;
    }
    if (!_controller.isAnimating) _controller.repeat(reverse: true);
    return FadeTransition(opacity: _controller, child: bar);
  }
}

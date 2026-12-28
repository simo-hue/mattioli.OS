import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../core/theme.dart';
import '../kit/evolve_header.dart';
import '../kit/evolve_surface.dart';
import '../../core/data_mode.dart';
import '../../core/rtl.dart';
import '../../providers/user_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../kit/evolve_route.dart';
import '../widgets/profile_avatar_image.dart';
import '../widgets/profile_image_cropper.dart';
import 'personal_info_screen.dart';
import 'app_settings_screen.dart';
import 'notification_settings_screen.dart';
import 'privacy_settings_screen.dart';
import 'subscription_screen.dart';
import 'app_logs_screen.dart';
import '../../core/haptics.dart';
import '../../core/app_logger.dart';
import '../../providers/tutorial_provider.dart';
import '../../i18n/translations.g.dart';
import '../kit/evolve_dialog.dart';
import '../kit/evolve_section_header.dart';
import '../kit/evolve_sheet.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  static Route route() => evolveRoute((context) => const ProfileScreen());

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  File? _profileImage;
  final ImagePicker _picker = ImagePicker();
  String? _appVersion;

  @override
  void initState() {
    super.initState();
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() {
          _appVersion = info.version;
        });
      }
    } catch (e) {
      // Ignore
    }
  }

  Future<void> _pickImage() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );

      if (image != null) {
        var selectedFile = File(image.path);

        // Let the user crop the image
        if (!mounted) return;
        final Uint8List? croppedBytes = await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) =>
                ProfileImageCropper(image: FileImage(selectedFile)),
          ),
        );

        if (croppedBytes == null) return;
        await selectedFile.writeAsBytes(croppedBytes, flush: true);

        if (ref.read(activeDataModeProvider) == AppDataMode.private) {
          final supportDir = await getApplicationSupportDirectory();
          final avatarDir = Directory(
            p.join(supportDir.path, 'private_profile'),
          );
          await avatarDir.create(recursive: true);
          final avatarFile = File(
            p.join(avatarDir.path, 'avatar.png'), // cropped image is always png
          );
          selectedFile = await selectedFile.copy(avatarFile.path);
          // The avatar path is stable (avatar.<ext>), so overwriting it leaves
          // Flutter's ImageCache holding the OLD decoded bytes — evict so this
          // screen and every other page (dashboard header) re-read the new file
          // instead of showing the previous photo.
          await FileImage(File(selectedFile.path)).evict();
          await ref
              .read(userProfileProvider.notifier)
              .updatePrivateAvatar(selectedFile.path);
        }
        // The gallery picker (and the private-avatar file work) are async gaps
        // the user can abandon by leaving the screen — guard before setState /
        // haptic touch this disposed State's `ref`.
        if (!mounted) return;
        setState(() {
          _profileImage = selectedFile;
        });
        ref.hapticMedium();
      }
    } catch (e, stack) {
      AppLogger.error('Error picking image', e, stack);
    }
  }

  Future<void> _showLogoutConfirmationDialog(BuildContext context) async {
    final confirmed = await showEvolveConfirm(
      context: context,
      title: context.t.profile.confirmLogout,
      message: context.t.profile.confirmLogoutMessage,
      confirmLabel: context.t.profile.logout,
      isDestructive: true,
    );
    if (!confirmed) return;
    if (!mounted) return;
    ref.hapticHeavy();
    await ref.read(authProvider.notifier).logout();
    if (context.mounted) {
      context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPrivateMode =
        ref.watch(activeDataModeProvider) == AppDataMode.private;
    final userProfile = ref.watch(userProfileProvider);
    final primaryColor = Theme.of(context).colorScheme.primary;
    final settings = ref.watch(settingsProvider);
    final isPro = settings.isPro && !isPrivateMode;

    final String dobRaw = context.t.profile.personalInfo.dateOfBirth;
    final String dobCapitalized = dobRaw.isNotEmpty
        ? '${dobRaw[0].toUpperCase()}${dobRaw.substring(1).toLowerCase()}'
        : dobRaw;

    final classic = context.appColors.isClassic;
    final personalInfoSubtitle =
        '${context.t.profile.personalInfo.firstName}, ${context.t.profile.personalInfo.lastName}, $dobCapitalized';

    return Scaffold(
      backgroundColor: context.appColors.background,
      body: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverAppBar(
            expandedHeight:
                (classic ? 200 : 236) +
                (MediaQuery.textScalerOf(context).scale(48) - 48).clamp(
                  0,
                  double.infinity,
                ),
            pinned: true,
            stretch: true,
            backgroundColor: context.appColors.background,
            elevation: 0,
            leading: IconButton(
              icon: DirectionalIcon(
                LucideIcons.chevronLeft,
                LucideIcons.chevronRight,
                color: context.appColors.foreground,
              ),
              onPressed: () => Navigator.pop(context),
            ),
            flexibleSpace: FlexibleSpaceBar(
              stretchModes: const [
                StretchMode.zoomBackground,
                StretchMode.blurBackground,
              ],
              background: Stack(
                children: [
                  if (!classic)
                    PositionedDirectional(
                      top: 0,
                      start: 0,
                      end: 0,
                      height: 164,
                      child: ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (bounds) => const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.white,
                            Colors.white,
                            Colors.transparent,
                          ],
                          stops: [0, .54, 1],
                        ).createShader(bounds),
                        child: const EvolveField(shape: FieldShape.pulse),
                      ),
                    ),
                  Container(
                    padding: EdgeInsets.only(top: classic ? 24 : 60),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        GestureDetector(
                          onTap: _pickImage,
                          child: Stack(
                            children: [
                              Container(
                                width: 90,
                                height: 90,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: classic
                                      ? null
                                      : context.appColors.cardElevated,
                                  gradient: classic
                                      ? LinearGradient(
                                          colors: [
                                            primaryColor.withValues(alpha: .1),
                                            primaryColor.withValues(alpha: .05),
                                          ],
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        )
                                      : null,
                                  border: classic
                                      ? Border.all(
                                          color: isPro
                                              ? context.appColors.gold
                                              : primaryColor.withValues(
                                                  alpha: .2,
                                                ),
                                          width: 2,
                                        )
                                      : null,
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(45),
                                  child: _profileImage != null
                                      ? Image.file(
                                          _profileImage!,
                                          fit: BoxFit.cover,
                                        )
                                      : ProfileAvatarImage(
                                          avatarUrl: userProfile.avatarUrl,
                                          isPrivate: isPrivateMode,
                                        ),
                                ),
                              ),
                              PositionedDirectional(
                                bottom: 0,
                                end: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: primaryColor,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: context.appColors.background,
                                      width: 2,
                                    ),
                                  ),
                                  child: Icon(
                                    LucideIcons.camera,
                                    size: 14,
                                    color: context.appColors.background,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          userProfile.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.appColors.foreground,
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (!isPrivateMode)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: primaryColor.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: context.appColors.success.withValues(
                                      alpha: 0.2,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      LucideIcons.shieldCheck,
                                      size: 10,
                                      color: context.appColors.success,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      context.t.profile.accountVerified,
                                      style: TextStyle(
                                        color: context.appColors.success,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (isPro) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: context.appColors.gold.withValues(
                                    alpha: 0.1,
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: context.appColors.gold.withValues(
                                      alpha: 0.2,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      LucideIcons.crown,
                                      size: 10,
                                      color: context.appColors.gold,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'PRO',
                                      style: TextStyle(
                                        color: context.appColors.gold,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),

            sliver: SliverList(
              delegate: SliverChildListDelegate([
                EvolveSectionHeader(
                  context.t.profile.accountSettingsHeader,
                  padding: EdgeInsets.zero,
                ),
                const SizedBox(height: 8),
                _buildProfileOption(
                  context: context,
                  icon: LucideIcons.user,
                  title: context.t.profile.personalInfoTitle,
                  subtitle: personalInfoSubtitle,
                  onTap: () {
                    Navigator.push(context, PersonalInfoScreen.route());
                  },
                ),
                // Shown in EVERY mode. It used to be hidden in Private mode,
                // which meant a Private-mode user had no route to the Terms of
                // Use (EULA) or the privacy policy anywhere in the app after
                // onboarding — the paywall was the only screen carrying them.
                // In Private mode this now opens a screen saying there is
                // nothing to buy, which is both true and the clearest possible
                // answer to Guideline 5.1.1(v).
                _buildProfileOption(
                  context: context,
                  icon: LucideIcons.creditCard,
                  title: context.t.common.subscription,
                  subtitle: isPrivateMode
                      ? context.t.subscription.privateTitle
                      : (settings.isPro
                            ? context.t.profile.manageProPlan
                            : context.t.profile.upgradeToPro),
                  onTap: () {
                    Navigator.push(context, SubscriptionScreen.route());
                  },
                ),
                _buildProfileOption(
                  context: context,
                  icon: LucideIcons.settings,
                  title: context.t.common.appSettings,
                  subtitle: context.t.profile.appSettingsSubtitle,
                  onTap: () {
                    Navigator.push(context, AppSettingsScreen.route());
                  },
                ),
                _buildProfileOption(
                  context: context,
                  icon: LucideIcons.bell,
                  title: context.t.common.notifications,
                  subtitle: context.t.profile.notificationsSubtitle,
                  onTap: () {
                    Navigator.push(context, NotificationSettingsScreen.route());
                  },
                ),
                _buildProfileOption(
                  context: context,
                  icon: LucideIcons.shield,
                  title: context.t.common.privacySecurity,
                  subtitle: context.t.profile.privacySubtitle,
                  onTap: () {
                    Navigator.push(context, PrivacySettingsScreen.route());
                  },
                ),
                const SizedBox(height: 24),
                EvolveSectionHeader(
                  context.t.profile.helpHeader,
                  padding: EdgeInsets.zero,
                ),
                const SizedBox(height: 8),
                _buildProfileOption(
                  context: context,
                  icon: LucideIcons.info,
                  title: context.t.profile.repeatTutorial,
                  subtitle: context.t.profile.viewGuideAgain,
                  onTap: () async {
                    Navigator.pop(context); // Torna alla home
                    unawaited(
                      ref
                          .read(tutorialProvider.notifier)
                          .setTutorialSeen(false),
                    );
                    unawaited(
                      ref
                          .read(goalsTutorialProvider.notifier)
                          .setTutorialSeen(false),
                    );
                    unawaited(
                      ref
                          .read(statsTutorialProvider.notifier)
                          .setTutorialSeen(false),
                    );
                  },
                ),
                const SizedBox(height: 24),
                EvolveSectionHeader(
                  context.t.profile.systemHeader,
                  padding: EdgeInsets.zero,
                ),
                const SizedBox(height: 8),
                _buildProfileOption(
                  context: context,
                  icon: LucideIcons.scrollText,
                  title: context.t.appLogs.title,
                  subtitle: context.t.appLogs.menuSubtitle,
                  onTap: () {
                    Navigator.push(context, AppLogsScreen.route());
                  },
                ),
                if (!isPrivateMode) ...[
                  _buildProfileOption(
                    context: context,
                    icon: LucideIcons.shieldCheck,
                    title: context.t.profile.usePrivateModeOnDevice,
                    subtitle: context.t.profile.privateModeSubtitle,
                    onTap: () async {
                      ref.hapticMedium();
                      await ref.read(authProvider.notifier).startPrivateMode();
                      if (context.mounted) {
                        Navigator.pop(context);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                ],
                // Logout Button
                GestureDetector(
                  onTap: () async {
                    ref.hapticLight();
                    if (isPrivateMode) {
                      await ref
                          .read(authProvider.notifier)
                          .returnToLoginFromPrivateMode();
                      if (context.mounted) {
                        context.go('/login');
                      }
                    } else {
                      unawaited(_showLogoutConfirmationDialog(context));
                    }
                  },
                  child: Container(
                    width: double.infinity,
                    height: 48,
                    decoration: BoxDecoration(
                      color: context.appColors.destructive.withValues(
                        alpha: 0.1,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: context.appColors.destructive.withValues(
                          alpha: 0.2,
                        ),
                        width: 1,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        isPrivateMode
                            ? context.t.profile.goToLogin
                            : context.t.profile.logout,
                        style: TextStyle(
                          color: context.appColors.destructive,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: Text(
                    _appVersion != null
                        ? context.t.profile.appVersion(version: _appVersion!)
                        : '',
                    style: TextStyle(
                      color: context.appColors.mutedForeground.withValues(
                        alpha: 0.5,
                      ),
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileOption({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: EvolveListSection(
        children: [
          EvolveListRow(
            leading: EvolveIconTile(icon: icon, tint: context.signal),
            title: title,
            subtitle: subtitle,
            showChevron: true,
            onTap: onTap,
          ),
        ],
      ),
    );
  }
}

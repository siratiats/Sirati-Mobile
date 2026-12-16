import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/auth_session.dart';
import 'package:sirati/shared/services/session_cache.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_list_section.dart';
import 'package:sirati/shared/widgets/components/liquid_glass_lens.dart';
import 'package:sirati/shared/widgets/components/premium_gold_rosette.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/profile_photo.dart';

/// Display-only profile summary (SIRATI-61 & SIRATI-63).
class ProfileSummaryCard extends StatelessWidget {
  const ProfileSummaryCard({super.key, required this.user});

  /// Crisp Pro status pill shown beside the user's name when subscribed.
  static const proBadgeKey = ValueKey('settings-pro-badge');

  final AuthUser? user;

  @override
  Widget build(BuildContext context) {
    final english = AppLocale.isEnglish(context);
    final l10n = AppLocalizations.of(context);
    final colors = context.sirati;
    final name = (user?.name.trim().isNotEmpty ?? false)
        ? user!.name
        : l10n.userFallback;
    final email = user?.email ?? '';
    final jobTitle = user?.displayJobTitle(english: english);

    // A one-row inset-grouped card, like the sections under it.
    return AppListSection(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: ValueListenableBuilder<AuthUser?>(
            valueListenable: SessionCache.instance.user,
            builder: (context, cached, _) {
              final current = cached ?? user;
              final isPremium = current?.subscriptionStatus.isPremium ?? false;
              return Row(
                children: [
                  // Same photo and Premium badge as Home; the session cache
                  // holds the newest photo right after an upload.
                  ProfilePhoto(
                    url: current?.avatarUrl,
                    name: name,
                    size: 64,
                    premium: isPremium,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xxs,
                          children: [
                            Text(
                              name,
                              textAlign: TextAlign.start,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.titleLg(colors),
                            ),
                            if (isPremium)
                              Container(
                                key: proBadgeKey,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.xs,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.amberLight,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: colors.onWarningContainer
                                        .withValues(alpha: 0.28),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const PremiumGoldRosette(
                                      size: 16,
                                      showGlow: false,
                                      animateSheen: false,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        english ? 'Premium' : 'بريميوم',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.of(
                                          context,
                                          AppTypography.labelSm,
                                          color: colors.onWarningContainer,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        if (jobTitle != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            jobTitle,
                            textAlign: TextAlign.start,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodySm(colors).copyWith(
                              color: colors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        if (email.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            email,
                            textAlign: TextAlign.start,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textDirection: TextDirection.ltr,
                            style: AppTextStyles.bodySm(colors).copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Tactile 3-way Light / System / Dark segmented pill with [AnimatedContainer],
/// [MotionMorph] icon transitions, [PressScale], and selection haptics.
class ThemeModeSelector extends StatelessWidget {
  const ThemeModeSelector({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l10n = AppLocalizations.of(context);
    final reduce = MotionSettings.reduce(context);
    final options = <({
      ThemeMode value,
      String label,
      IconData icon,
      IconData selectedIcon,
    })>[
      (
        value: ThemeMode.light,
        label: l10n.themeLight,
        icon: Icons.light_mode_outlined,
        selectedIcon: Icons.light_mode_rounded,
      ),
      (
        value: ThemeMode.system,
        label: l10n.themeSystem,
        icon: Icons.brightness_auto_outlined,
        selectedIcon: Icons.brightness_auto_rounded,
      ),
      (
        value: ThemeMode.dark,
        label: l10n.themeDark,
        icon: Icons.dark_mode_outlined,
        selectedIcon: Icons.dark_mode_rounded,
      ),
    ];

    final selectedIndex = options.indexWhere((o) => o.value == mode);
    final alignX = selectedIndex <= 0
        ? -1.0
        : selectedIndex == 1
            ? 0.0
            : 1.0;

    return Semantics(
      container: true,
      label: l10n.appearance,
      child: Container(
        decoration: BoxDecoration(
          color: c.surfaceLow,
          borderRadius: AppRadius.lgAll,
          border: Border.all(color: c.outline),
        ),
        padding: const EdgeInsets.all(AppSpacing.xxs),
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              Positioned.fill(
                child: ExcludeSemantics(
                  child: AnimatedAlign(
                    duration: reduce ? Duration.zero : MotionDurations.navIndicator,
                    curve: MotionCurves.expoOut,
                    alignment: AlignmentDirectional(alignX, 0),
                    child: FractionallySizedBox(
                      widthFactor: 1 / options.length,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: AppRadius.mdAll,
                          boxShadow:
                              AppShadows.of(c, elevation: AppElevation.raised),
                        ),
                        child: LiquidGlassLens(
                          fill: c.surface,
                          borderRadius: AppRadius.mdAll,
                          borderColor: c.primaryInk,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (final option in options)
                    Expanded(
                      child: _ThemePillSegment(
                        label: option.label,
                        icon: option.icon,
                        selectedIcon: option.selectedIcon,
                        selected: option.value == mode,
                        reduce: reduce,
                        onTap: () {
                          if (option.value == mode) return;
                          if (!reduce) {
                            unawaited(HapticFeedback.selectionClick());
                          }
                          onChanged(option.value);
                        },
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemePillSegment extends StatelessWidget {
  const _ThemePillSegment({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.selected,
    required this.reduce,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool selected;
  final bool reduce;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final fg = selected ? c.primaryInk : c.textSecondary;

    return PressScale(
      pressedScale: 0.96,
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          borderRadius: AppRadius.mdAll,
          splashFactory: reduce ? NoSplash.splashFactory : null,
          onTap: onTap,
          child: AnimatedContainer(
            duration: reduce ? Duration.zero : MotionDurations.medium,
            curve: MotionCurves.expoOut,
            constraints: const BoxConstraints(minHeight: AppTouchTarget.min),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xxs,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: Colors.transparent, // ignore: hardcoded_color -- transparent unselected card background
              borderRadius: AppRadius.mdAll,
              border: Border.all(
                color: selected ? c.primaryInk : Colors.transparent, // ignore: hardcoded_color -- transparent unselected border
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                MotionMorph(
                  morphKey: (icon, selected),
                  pop: !reduce && selected,
                  child: Icon(
                    selected ? selectedIcon : icon,
                    size: 18,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  softWrap: false,
                  textAlign: TextAlign.center,
                  style: AppTypography.of(
                    context,
                    AppTypography.labelMd,
                    color: fg,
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

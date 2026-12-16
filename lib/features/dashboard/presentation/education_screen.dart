import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/auth/presentation/sign_in_required_screen.dart';
import 'package:sirati/features/dashboard/application/education_interest_controller.dart';
import 'package:sirati/features/dashboard/presentation/home/home_glass_header.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/navigation/dashboard_scroll_end.dart';
import 'package:sirati/shared/services/session_cache.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_list_section.dart';
import 'package:sirati/shared/widgets/app_snack_bar.dart';
import 'package:sirati/shared/widgets/components/app_icon_badge.dart';
import 'package:sirati/shared/widgets/icons/icon_3d.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/screen_header.dart';

class EducationScreen extends ConsumerWidget {
  const EducationScreen({super.key});

  /// The grey grouped page behind the tab, for tests.
  static const pageKey = ValueKey('education-page');

  /// The "What's coming" section, for tests.
  static const upcomingKey = ValueKey('education-upcoming');

  /// Key for the reading-time pill on the [index]-th upcoming row.
  static ValueKey<String> readingTimeKeyFor(int index) =>
      ValueKey('education-reading-time-$index');

  Future<void> _onNotifyMe(BuildContext context, WidgetRef ref) async {
    if (!MotionSettings.reduce(context)) {
      unawaited(HapticFeedback.selectionClick());
    }
    if (SessionCache.instance.user.value == null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const SignInRequiredScreen(),
        ),
      );
      if (context.mounted && SessionCache.instance.user.value != null) {
        ref.invalidate(educationInterestProvider);
      }
      return;
    }

    final l10n = AppLocalizations.of(context);
    try {
      final ok = await ref.read(educationInterestProvider.notifier).register();
      if (!context.mounted) return;
      if (ok) {
        AppSnackBar.success(
          context,
          l10n.dashboardEducationInterestThanks,
        );
      }
    } on ApiException catch (e) {
      if (!context.mounted) return;
      AppSnackBar.fromException(context, e);
    } catch (_) {
      if (!context.mounted) return;
      AppSnackBar.error(
        context,
        l10n.coreApiErrorUnexpected,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = AppLocale.isEnglish(context);
    final l10n = AppLocalizations.of(context);
    final notified = ref.watch(educationInterestProvider).value ?? false;

    // Grouped grey page (iOS 26 inset-grouped pattern): the upcoming
    // features are one white section. Bottom stays open: the list scrolls
    // behind the floating bar.
    return ColoredBox(
      key: EducationScreen.pageKey,
      color: context.sirati.groupedBackground,
      child: Material(
        type: MaterialType.transparency,
        child: GroupedSurface(
        child: SafeArea(
          top: false,
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxContentWidth = constraints.maxWidth >= 1100
                  ? 920.0
                  : constraints.maxWidth >= 780
                      ? 760.0
                      : constraints.maxWidth;
              final horizontalPadding =
                  AppSpacing.pageGutter(constraints.maxWidth);

              return Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxContentWidth),
                  child: CustomScrollView(
                    slivers: [
                      PinnedHeaderSliver(
                        child: HomeGlassHeader(
                          child: SafeArea(
                            bottom: false,
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                horizontalPadding,
                                14,
                                horizontalPadding,
                                AppSpacing.xs,
                              ),
                              child: ScreenHeader(
                                english: english,
                                title: l10n.dashboardEducationTitle,
                                subtitle: l10n.dashboardEducationSubtitle,
                                showAvatar: false,
                                unreadCount: SessionCache.instance.unreadCount,
                                // Named routes, so guests get the sign-in invitation.
                                onNotifications: () => Navigator.of(context)
                                    .pushNamed(AppRoutes.notifications),
                                onAvatarTap: () => Navigator.of(context)
                                    .pushNamed(AppRoutes.settings),
                              ),
                            ),
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          horizontalPadding,
                          12,
                          horizontalPadding,
                          dashboardScrollEnd(context),
                        ),
                        sliver: SliverList.list(
                          children: [
                            MotionReveal(
                              order: 0,
                              child: _ComingSoonHero(
                                notified: notified,
                                onNotify: () =>
                                    unawaited(_onNotifyMe(context, ref)),
                              ),
                            ),
                            const SizedBox(height: 24),
                            // Three upcoming features as one inset-grouped section,
                            // each icon routed through a palette pair (icon
                            // foreground + soft container) so they adapt to dark mode
                            // and inherit any brand re-tune (SIRATI-101).
                            AppListSection(
                              key: EducationScreen.upcomingKey,
                              header: l10n.dashboardEducationWhatsComing,
                              children: [
                                MotionReveal(
                                  order: 1,
                                  child: _UpcomingFeatureRow(
                                    icon: Icons.auto_stories_rounded,
                                    icon3d: SiratiIcon3d.educationCourses,
                                    tone: AppIconBadgeTone.blue,
                                    motionDelay:
                                        const Duration(milliseconds: 120),
                                    motionTrigger: notified,
                                    title: l10n.dashboardEducationCoursesTitle,
                                    description:
                                        l10n.dashboardEducationCoursesBody,
                                  ),
                                ),
                                MotionReveal(
                                  order: 2,
                                  child: _UpcomingFeatureRow(
                                    icon: Icons.record_voice_over_rounded,
                                    icon3d: SiratiIcon3d.educationInterview,
                                    tone: AppIconBadgeTone.purple,
                                    motionDelay:
                                        const Duration(milliseconds: 240),
                                    motionTrigger: notified,
                                    title:
                                        l10n.dashboardEducationInterviewTitle,
                                    description:
                                        l10n.dashboardEducationInterviewBody,
                                  ),
                                ),
                                MotionReveal(
                                  order: 3,
                                  child: _UpcomingFeatureRow(
                                    icon: Icons.verified_rounded,
                                    icon3d: SiratiIcon3d.educationAtsGuide,
                                    tone: AppIconBadgeTone.orange,
                                    motionDelay:
                                        const Duration(milliseconds: 360),
                                    motionTrigger: notified,
                                    title:
                                        l10n.dashboardEducationAtsGuidesTitle,
                                    description:
                                        l10n.dashboardEducationAtsGuidesBody,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 24),
                            const MotionReveal(
                              order: 4,
                              child: _CvCtaCard(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
      ),
    );
  }
}

/// Borderless, unshadowed card in the page's fill (white on the grouped
/// page), the iOS 26 card shape.
class _GroupedCard extends StatelessWidget {
  const _GroupedCard({required this.padding, required this.child});

  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: PageSurface.fillOf(context),
        borderRadius: AppRadius.cardAll,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _ComingSoonHero extends StatelessWidget {
  final bool notified;
  final VoidCallback onNotify;

  const _ComingSoonHero({
    required this.notified,
    required this.onNotify,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _GroupedCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ExcludeSemantics(
            child: Icon3d(
              SiratiIcon3d.educationCap,
              size: 76,
              ambientGlow: context.sirati.primary,
              motionTrigger: notified,
              fallback: Icons.school_rounded,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: context.sirati.primaryLight,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 14,
                  color: context.sirati.primaryInk,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    l10n.dashboardEducationComingSoonBadge,
                    style: AppTypography.of(
                      context,
                      AppTypography.labelSm,
                      color: context.sirati.primaryInk,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.dashboardEducationHeroTitle,
            textAlign: TextAlign.center,
            style: AppTextStyles.titleLg(context.sirati),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.dashboardEducationHeroBody,
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyMd(context.sirati).copyWith(
              color: context.sirati.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),
          PressScale(
            enabled: !notified,
            child: ElevatedButton.icon(
              onPressed: notified ? null : onNotify,
              style: ElevatedButton.styleFrom(
                backgroundColor: context.sirati.primary,
                foregroundColor: context.sirati.onPrimary,
                // "Registered" is a confirmation, not an unavailable action:
                // show it in the success pair rather than greyed out.
                disabledBackgroundColor: context.sirati.successLight,
                disabledForegroundColor: context.sirati.onSuccessContainer,
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                minimumSize: const Size(0, 48),
                // The theme's teal capsule.
              ),
              // The button turns into its confirmation: the bell pops into
              // a tick and the label cross-fades.
              icon: MotionMorph(
                morphKey: notified,
                child: Icon(
                  notified
                      ? Icons.check_circle_rounded
                      : Icons.notifications_active_rounded,
                  size: 18,
                ),
              ),
              label: MotionMorph(
                morphKey: notified,
                pop: false,
                child: Text(
                  notified
                      ? l10n.dashboardEducationInterestRegistered
                      : AppLocalizations.of(context).registerInterest,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One flat row of the "What's coming" section: icon box, title and the
/// full description (never truncated; it is the only copy).
class _UpcomingFeatureRow extends StatelessWidget {
  final IconData icon;
  final SiratiIcon3d icon3d;
  final AppIconBadgeTone tone;
  final Duration motionDelay;
  final Object? motionTrigger;
  final String title;
  final String description;

  const _UpcomingFeatureRow({
    required this.icon,
    required this.icon3d,
    required this.tone,
    this.motionDelay = Duration.zero,
    this.motionTrigger,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;

    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: AppListSection.rowPadding,
          vertical: 12,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: AppIconBadge(
                icon: icon,
                tone: tone,
                size: 48,
                iconSize: 22,
                radius: 12,
                softFill: true,
                glyph: Icon3d(
                  icon3d,
                  size: 40,
                  delay: motionDelay,
                  motionTrigger: motionTrigger,
                  fallback: icon,
                ),
              ),
            ),
            const SizedBox(width: AppListTileMetrics.gap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.start,
                    style: AppTextStyles.titleSm(c),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    textAlign: TextAlign.start,
                    style: AppTextStyles.bodySm(c).copyWith(
                      color: c.textSecondary,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CvCtaCard extends StatelessWidget {
  const _CvCtaCard();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _GroupedCard(
      padding: const EdgeInsets.all(18),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 200, maxWidth: 500),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.dashboardEducationCtaTitle,
                  textAlign: TextAlign.start,
                  style: AppTextStyles.titleSm(context.sirati),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.dashboardEducationCtaBody,
                  textAlign: TextAlign.start,
                  style: AppTextStyles.bodySm(context.sirati).copyWith(
                    color: context.sirati.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          PressScale(
            child: ElevatedButton(
              onPressed: () {
                if (!MotionSettings.reduce(context)) {
                  unawaited(HapticFeedback.selectionClick());
                }
                Navigator.of(context).pushNamed(AppRoutes.createCv);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: context.sirati.primary,
                foregroundColor: context.sirati.onPrimary,
                minimumSize: const Size(0, 48),
              ),
              child: Text(l10n.dashboardCreateCv),
            ),
          ),
        ],
      ),
    );
  }
}

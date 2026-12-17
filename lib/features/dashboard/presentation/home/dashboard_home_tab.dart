import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/ats_scanner/presentation/cv_analysis_screen.dart';
import 'package:sirati/features/cv_builder/application/my_cvs_controller.dart';
import 'package:sirati/features/dashboard/application/dashboard_controller.dart';
import 'package:sirati/features/dashboard/application/history_controllers.dart';
import 'package:sirati/features/dashboard/domain/dashboard_summary.dart';
import 'package:sirati/features/dashboard/presentation/home/dashboard_home_header.dart';
import 'package:sirati/features/dashboard/presentation/home/dashboard_jobs_section.dart';
import 'package:sirati/features/dashboard/presentation/home/home_career_cockpit_card.dart';
import 'package:sirati/features/dashboard/presentation/home/home_glass_header.dart';
import 'package:sirati/features/dashboard/presentation/home/home_improve_cv_card.dart';
import 'package:sirati/features/dashboard/presentation/home/home_intro.dart';
import 'package:sirati/features/dashboard/presentation/home/home_job_match_diff_card.dart';
import 'package:sirati/features/dashboard/presentation/home/home_large_title.dart';
import 'package:sirati/features/dashboard/presentation/home/home_latest_cv_section.dart';
import 'package:sirati/features/dashboard/presentation/home/home_premium_card.dart';
import 'package:sirati/features/dashboard/presentation/home/home_pressable_card.dart';
import 'package:sirati/features/jobs/application/job_news_controllers.dart';
import 'package:sirati/features/settings/presentation/notifications_screen.dart';
import 'package:sirati/features/settings/presentation/settings_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/navigation/dashboard_scroll_end.dart';
import 'package:sirati/shared/navigation/dashboard_tab.dart';
import 'package:sirati/shared/premium/premium_ui.dart';
import 'package:sirati/shared/services/session_cache.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/app_icon_badge.dart';
import 'package:sirati/shared/widgets/icons/icon_3d.dart';
import 'package:sirati/shared/widgets/loading/app_async_body.dart';
import 'package:sirati/shared/widgets/loading/app_skeleton.dart';
import 'package:sirati/shared/widgets/loading/async_value_snapshot.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/offline_cache_banner.dart';
import 'package:sirati/shared/widgets/sirati_refresh_indicator.dart';

/// Home tab in Direction B2 ("Career Cockpit + Diff Proof") with iOS 26
/// floating glass profile/notifications pill, collapsing large title, deep
/// teal Career Cockpit hero with live ATS gauge and docked Create/Scan bar,
/// live AI Job Match diff proof card, grouped latest Saudi jobs, latest CV,
/// compact Education preview, and free-only Premium card.
class DashboardHomeTab extends ConsumerWidget {
  const DashboardHomeTab({super.key, required this.onNavigate});

  final ValueChanged<DashboardTab> onNavigate;

  /// Resets the once-per-session home intro gate for widget tests.
  @visibleForTesting
  static void resetIntroForTesting() =>
      MotionSessionCache.homeIntroPlayed = false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = AppLocale.isEnglish(context);
    final summary = ref.watch(dashboardProvider(english));

    // Bottom stays open: the list scrolls behind the floating bar. The plain
    // page is painted here: the shell's background is the warm one.
    return ColoredBox(
      color: context.sirati.pageBackground,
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

            Widget shell(Widget child) => Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxContentWidth),
                    child: child,
                  ),
                );

            return AppAsyncBody<DashboardSummary>(
              snapshot: summary.toSnapshot(),
              english: english,
              onRetry: () => ref.invalidate(dashboardProvider(english)),
              errorMessage: (error) => error is ApiException
                  ? error.displayMessage
                  : AppLocalizations.of(context).dashboardHomeLoadFailed,
              loading: SafeArea(
                bottom: false,
                child: shell(
                  DashboardSkeleton(horizontalPadding: horizontalPadding),
                ),
              ),
              builder: (data) => shell(
                _DashboardList(
                  summary: data,
                  english: english,
                  horizontalPadding: horizontalPadding,
                  onRefresh: () async {
                    await refreshDashboard(ref, english: english);
                    if (!context.mounted) return;
                    await refreshMyCvs(ref, english: english);
                    if (!context.mounted) return;
                    ref.invalidate(latestDashboardCvProvider(english));
                    ref.invalidate(generatedCvsHistoryProvider);
                    ref.invalidate(analysesHistoryProvider);
                    ref.invalidate(homeLatestJobsProvider(english));
                  },
                  onNavigate: onNavigate,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DashboardList extends StatefulWidget {
  const _DashboardList({
    required this.summary,
    required this.english,
    required this.horizontalPadding,
    required this.onRefresh,
    required this.onNavigate,
  });

  final DashboardSummary summary;
  final bool english;
  final double horizontalPadding;
  final Future<void> Function() onRefresh;
  final ValueChanged<DashboardTab> onNavigate;

  @override
  State<_DashboardList> createState() => _DashboardListState();
}

/// Home builds up once per app launch: the profile row drops in, the start
/// cards grow in and a flash of light sweeps across each, the services pop
/// in one after another, and the sections below rise in. Later visits (tab
/// changes, refreshes, reloading the data) show Home straight away, and the
/// OS "remove animations" setting skips the intro.
class _DashboardListState extends State<_DashboardList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: MotionDurations.homeIntro,
  );
  bool _introStarted = false;

  /// The large title, so the pinned bar knows when it has scrolled under.
  final _largeTitleKey = GlobalKey();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_introStarted) return;
    _introStarted = true;
    // Play at most once per app session; warm returns and reduced motion snap
    // immediately to the settled state.
    if (MotionSessionCache.homeIntroPlayed || MotionSettings.reduce(context)) {
      _intro.value = 1;
    } else {
      MotionSessionCache.homeIntroPlayed = true;
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  Widget _enter(
    double begin,
    double end,
    Widget child, {
    HomeIntroMotion motion = HomeIntroMotion.rise,
  }) =>
      HomeIntroItem(
        animation: _intro,
        begin: begin,
        end: end,
        motion: motion,
        child: child,
      );

  void _push(BuildContext context, Widget screen) {
    unawaited(
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final gutter = EdgeInsets.symmetric(horizontal: widget.horizontalPadding);

    return SiratiRefreshIndicator(
      onRefresh: widget.onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          // The pill stays pinned and the bar turns to glass once the page
          // scrolls under it; the small title shows once the large one has
          // gone under the bar.
          PinnedHeaderSliver(
            child: HomeGlassHeader(
              collapseAfter: _largeTitleKey,
              child: _enter(
                0,
                .30,
                motion: HomeIntroMotion.drop,
                DashboardHomeHeader(
                  name: widget.summary.name,
                  unreadCount: widget.summary.unreadNotifications ??
                      SessionCache.instance.unreadCount,
                  onNotifications: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const NotificationsScreen(),
                      ),
                    );
                    // Reading notifications changes the unread badge.
                    if (context.mounted) await widget.onRefresh();
                  },
                  onAvatarTap: () => _push(context, const SettingsScreen()),
                  onPlanTap: () async {
                    await openPremium(context);
                    if (context.mounted) await widget.onRefresh();
                  },
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: KeyedSubtree(
              key: _largeTitleKey,
              child: _enter(
                .02,
                .32,
                HomeLargeTitle(
                  name: widget.summary.name,
                  subtitle: l.homeProfileSubtitle,
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.only(bottom: dashboardScrollEnd(context)),
            sliver: SliverList.list(
              children: [
                if (widget.summary.offline)
                  Padding(
                    padding: gutter.copyWith(top: AppSpacing.sm),
                    child: OfflineCacheBanner(
                      english: widget.english,
                      surface: 'dashboard',
                    ),
                  ),
                const SizedBox(height: 16),
                // Direction B2: Committed deep teal Career Cockpit hero with
                // equal outer edges, live ATS ring, and docked Create / Scan bar.
                Padding(
                  padding: gutter,
                  child: _enter(
                    .08,
                    .42,
                    motion: HomeIntroMotion.zoom,
                    HomeCareerCockpitCard(
                      summary: widget.summary,
                      onCreateCv: () => unawaited(
                        Navigator.pushNamed(context, AppRoutes.createCv),
                      ),
                      onScanPdf: () =>
                          _push(context, const CvAnalysisScreen()),
                      onOpenScore: (cvId) => _push(
                        context,
                        CvAnalysisScreen(initialCvId: cvId),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Prominent entry point for "حسّن سيرتك" (Improve Your CV).
                Padding(
                  padding: gutter,
                  child: _enter(
                    .16,
                    .50,
                    motion: HomeIntroMotion.rise,
                    HomeImproveCvCard(
                      onTap: () async {
                        await Navigator.pushNamed(context, AppRoutes.improveCv);
                        // Improving a CV can create a new GeneratedCv.
                        if (context.mounted) await widget.onRefresh();
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Direction B2 signature product-proof card: live CV bullet
                // diff preview for AI Job Match.
                Padding(
                  padding: gutter,
                  child: _enter(
                    .22,
                    .56,
                    motion: HomeIntroMotion.rise,
                    HomeJobMatchDiffCard(
                      onTap: () async {
                        await Navigator.pushNamed(context, AppRoutes.jobMatch);
                        // Job match can create a tailored CV.
                        if (context.mounted) await widget.onRefresh();
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Padding(
                  padding: gutter,
                  child: _enter(
                    .40,
                    .74,
                    DashboardJobsSection(
                      onViewAll: () => widget.onNavigate(DashboardTab.jobNews),
                      onOpenSaved: () => widget.onNavigate(DashboardTab.myCvs),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Padding(
                  padding: gutter,
                  child: _enter(
                    .50,
                    .86,
                    HomeLatestCvSection(
                      onViewAll: () => widget.onNavigate(DashboardTab.myCvs),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: gutter,
                  child: _enter(
                    .56,
                    .92,
                    _EducationSoonStrip(label: l.homeServiceEducation),
                  ),
                ),
                // Free accounts only; collapses to nothing for Premium.
                _enter(.60, 1,
                    HomePremiumCard(padding: gutter.copyWith(top: 16))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact single-row "coming soon" roadmap strip for Learning / Education.
class _EducationSoonStrip extends StatelessWidget {
  const _EducationSoonStrip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l = AppLocalizations.of(context);

    return HomePressableCard(
      inkKey: const ValueKey('home-service-education'),
      onTap: null,
      semanticsLabel: l.homeServiceSoonA11y(label),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            AppIconBadge(
              icon: Icons.school_outlined,
              tone: AppIconBadgeTone.neutral,
              size: 46,
              iconSize: 20,
              radius: 12,
              softFill: true,
              glyph: Icon3d(
                SiratiIcon3d.educationCap,
                size: 38,
                ambientGlow: c.primary,
                fallback: Icons.school_outlined,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: 14,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: c.borderStrong),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l.homeSoon,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.schedule_rounded,
                      size: 12,
                      color: c.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

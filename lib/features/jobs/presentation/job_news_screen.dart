import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/routing/expand_page_route.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/jobs/application/job_news_controllers.dart';
import 'package:sirati/features/jobs/domain/job_news_feed.dart';
import 'package:sirati/features/jobs/domain/job_news_filters.dart';
import 'package:sirati/features/jobs/presentation/job_news_detail_screen.dart';
import 'package:sirati/features/jobs/presentation/job_news_loader_screen.dart';
import 'package:sirati/features/jobs/presentation/widgets/featured_job_card.dart';
import 'package:sirati/features/jobs/presentation/widgets/job_news_card.dart';
import 'package:sirati/features/jobs/presentation/widgets/job_news_common.dart';
import 'package:sirati/features/jobs/presentation/widgets/job_news_filters_bar.dart';
import 'package:sirati/features/jobs/presentation/widgets/matched_preset_note.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/layout/adaptive_layout.dart';
import 'package:sirati/shared/models/job_news.dart';
import 'package:sirati/shared/navigation/dashboard_scroll_end.dart';
import 'package:sirati/shared/services/session_cache.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/home_glass_header.dart';
import 'package:sirati/shared/widgets/empty_state.dart';
import 'package:sirati/shared/widgets/fresh_glint.dart';
import 'package:sirati/shared/widgets/loading/app_async_body.dart';
import 'package:sirati/shared/widgets/loading/app_skeleton.dart';
import 'package:sirati/shared/widgets/loading/async_value_snapshot.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/motion/container_morph_route.dart';
import 'package:sirati/shared/widgets/offline_cache_banner.dart';
import 'package:sirati/shared/widgets/screen_header.dart';
import 'package:sirati/shared/widgets/sirati_refresh_indicator.dart';

/// Job-news tab: search, preset / category / city filters, a featured
/// posting, then the rest of the list. Data comes from [jobNewsFeedProvider].
class JobNewsScreen extends ConsumerStatefulWidget {
  const JobNewsScreen({super.key, this.isActive = true});

  /// Stable key for the Expanded (>= 840dp) Master-Detail split container.
  static const masterDetailKey = ValueKey('jobs-master-detail');

  /// Whether this tab is currently visible in the dashboard shell.
  final bool isActive;

  @override
  ConsumerState<JobNewsScreen> createState() => _JobNewsScreenState();
}

class _JobNewsScreenState extends ConsumerState<JobNewsScreen> {
  final _searchController = TextEditingController();
  final _scrollVelocity = ScrollVelocityTracker();
  Timer? _searchDebounce;

  @override
  void didUpdateWidget(covariant JobNewsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Returning to the tab always refetches so backend changes show up
    // immediately instead of after a restart or cache expiry.
    // After the frame: this runs mid-build, and the refresh dirties other
    // widgets watching the feed (the Home tab's jobs section).
    if (widget.isActive && !oldWidget.isActive) {
      final english = AppLocale.isEnglish(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(refreshJobNews(ref, english: english));
      });
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _scrollVelocity.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) ref.read(jobNewsFiltersProvider.notifier).setQuery(value);
    });
  }

  void _clearFilters() {
    _searchDebounce?.cancel();
    _searchController.clear();
    ref.read(jobNewsFiltersProvider.notifier).clear();
  }

  void _openJob(JobNews item, {ExpandOrigin? origin}) {
    final c = context.sirati;
    final Route<void> route = origin != null
        ? ContainerMorphRoute<void>(
            origin: origin,
            surfaceColor: JobNewsCard.surfaceColorOf(context),
            destinationColor: c.groupedBackground,
            verticalVelocity: _scrollVelocity.currentVelocity,
            builder: (_) => JobNewsDetailScreen(item: item),
          )
        : MaterialPageRoute<void>(
            builder: (_) => JobNewsDetailScreen(item: item),
          );
    unawaited(Navigator.of(context).push(route));
  }

  JobNews? _resolveSelectedJob(
    JobNewsFeed data,
    DateTime now,
    JobNewsSelection? selection,
  ) {
    final featured = data.featuredAt(now);
    final latest = data.latestAt(now);
    final ordered = <JobNews>[
      if (featured != null) featured,
      ...latest,
    ];
    final selectedId = selection?.jobId;
    if (selectedId != null) {
      for (final item in ordered) {
        if (item.id == selectedId) return item;
      }
      // Explicitly selected job is not in the current list (e.g. opened from a
      // notification while filtered or paginated) — let the loader fetch it.
      return null;
    }
    if (ordered.isEmpty) return null;
    return ordered.first;
  }

  @override
  Widget build(BuildContext context) {
    final english = AppLocale.isEnglish(context);
    final feed = ref.watch(jobNewsFeedProvider(english));
    final filters = ref.watch(jobNewsFiltersProvider);
    final selection = ref.watch(jobNewsSelectionProvider);
    final layout = AdaptiveLayout.of(context);

    // Top & bottom stay open: the pinned glass header pads below the status
    // bar and the list scrolls behind the floating bottom bar.
    return Material(
      color: context.sirati.pageBackground,
      child: SafeArea(
        top: false,
        bottom: false,
        child: LayoutBuilder(
        builder: (context, constraints) {
          final useMasterDetail =
              layout.useMasterDetail && constraints.maxWidth >= 720;
          final horizontalPadding = AppSpacing.pageGutter(constraints.maxWidth);

          Widget shell(Widget child) => AdaptiveContentWidth(child: child);

          void retry() => ref.invalidate(jobNewsFeedProvider(english));

          Widget buildList(
            JobNewsFeed data, {
            String? errorMessage,
            required double padding,
            required bool enableHero,
            required void Function(JobNews item, {ExpandOrigin? origin}) onOpen,
          }) =>
              HeroMode(
                enabled: enableHero,
                child: _JobNewsList(
                  feed: data,
                  filters: filters,
                  english: english,
                  horizontalPadding: padding,
                  isReloading: feed.isLoading,
                  errorMessage: errorMessage,
                  enableHero: enableHero,
                  onRetry: retry,
                  searchController: _searchController,
                  onSearchChanged: _onSearchChanged,
                  onClearFilters: _clearFilters,
                  onRefresh: () => refreshJobNews(ref, english: english),
                  onOpenJob: onOpen,
                  scrollVelocity: _scrollVelocity,
                ),
              );

          Widget list(JobNewsFeed data, {String? errorMessage}) {
            if (!useMasterDetail) {
              return shell(
                buildList(
                  data,
                  errorMessage: errorMessage,
                  padding: horizontalPadding,
                  enableHero: widget.isActive,
                  onOpen: _openJob,
                ),
              );
            }

            final now = DateTime.now();
            final selectedJob = errorMessage != null
                ? null
                : _resolveSelectedJob(data, now, selection);
            final emphasizeTailorCv = selection != null &&
                selectedJob != null &&
                selection.jobId == selectedJob.id &&
                selection.emphasizeTailorCv;
            final hinge = layout.verticalHingeBounds;
            final isRtl = Directionality.of(context) == TextDirection.rtl;
            var masterWidth = (constraints.maxWidth * 0.40).clamp(340.0, 420.0);
            double? hingeGap;
            if (hinge != null && layout.width > 0) {
              final leadingInset = (layout.width - constraints.maxWidth)
                  .clamp(0.0, double.infinity);
              final rawStartSpan =
                  isRtl ? (layout.width - hinge.right) : hinge.left;
              final startSpan = rawStartSpan - leadingInset;
              final endSpan = constraints.maxWidth - startSpan - hinge.width;
              if (startSpan >= 280 && endSpan >= 320) {
                masterWidth = startSpan;
                hingeGap = hinge.width;
              }
            }
            final masterPadding = AppSpacing.pageGutter(masterWidth);
            final c = context.sirati;

            return Row(
              key: JobNewsScreen.masterDetailKey,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: masterWidth,
                  child: buildList(
                    data,
                    errorMessage: errorMessage,
                    padding: masterPadding,
                    enableHero: false,
                    onOpen: (item, {origin}) {
                      ref
                          .read(jobNewsSelectionProvider.notifier)
                          .select(item.id);
                    },
                  ),
                ),
                if (hingeGap != null && hingeGap > 0)
                  SizedBox(
                    width: hingeGap,
                    child: Center(
                      child: VerticalDivider(
                        width: 1,
                        thickness: 0.5,
                        color: c.separator,
                      ),
                    ),
                  )
                else
                  VerticalDivider(
                    width: 1,
                    thickness: 0.5,
                    color: c.separator,
                  ),
                Expanded(
                  child: selectedJob != null
                      ? JobNewsDetailScreen(
                          key: ValueKey(
                            'job-detail-${selectedJob.id}-$emphasizeTailorCv',
                          ),
                          item: selectedJob,
                          emphasizeTailorCv: emphasizeTailorCv,
                          embedded: true,
                        )
                      : selection != null
                          ? JobNewsLoaderScreen(
                              key: ValueKey(
                                'job-detail-loader-${selection.jobId}-${selection.emphasizeTailorCv}',
                              ),
                              jobId: selection.jobId,
                              emphasizeTailorCv: selection.emphasizeTailorCv,
                              embedded: true,
                            )
                          : GroupedSurface(
                              child: Scaffold(
                                body: Center(
                                  child: Icon(
                                    Icons.work_outline_rounded,
                                    size: 48,
                                    color: c.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                ),
              ],
            );
          }

          return AppAsyncBody<JobNewsFeed>(
            snapshot: feed.toSnapshot(),
            english: english,
            onRetry: retry,
            fallbackOnEmptyError: const JobNewsFeed.empty(),
            errorMessage: (error) => error is ApiException
                ? error.displayMessage
                : AppLocalizations.of(context).jobsLoadFailed,
            // Offline takes the whole tab (nothing can load); any other
            // failure keeps the search and chips so the filters that
            // failed stay visible and changeable, and never shows the
            // previous results as if they were current.
            errorBuilder: (error, message) =>
                error is ApiException && error.type == ApiErrorType.network
                    ? SafeArea(
                        bottom: false,
                        child: AppErrorState(
                          message: message,
                          english: english,
                          exception: error,
                          onRetry: () => refreshJobNews(ref, english: english),
                          onOpenSaved: () =>
                              Navigator.of(context).pushNamed(AppRoutes.myCvs),
                        ),
                      )
                    : list(const JobNewsFeed.empty(), errorMessage: message),
            loading: SafeArea(
              bottom: false,
              child: shell(
                JobNewsSkeleton(horizontalPadding: horizontalPadding),
              ),
            ),
            builder: list,
          );
        },
      ),
      ),
    );
  }
}

class _JobNewsList extends ConsumerWidget {
  const _JobNewsList({
    required this.feed,
    required this.filters,
    required this.english,
    required this.horizontalPadding,
    required this.isReloading,
    required this.errorMessage,
    required this.enableHero,
    required this.onRetry,
    required this.searchController,
    required this.onSearchChanged,
    required this.onClearFilters,
    required this.onRefresh,
    required this.onOpenJob,
    required this.scrollVelocity,
  });

  final JobNewsFeed feed;
  final JobNewsFilters filters;
  final bool english;
  final double horizontalPadding;
  final bool isReloading;

  /// Set when the last load failed: shown with [onRetry] in place of results.
  final String? errorMessage;
  final bool enableHero;
  final VoidCallback onRetry;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearFilters;
  final Future<void> Function() onRefresh;
  final void Function(JobNews item, {ExpandOrigin? origin}) onOpenJob;
  final ScrollVelocityTracker scrollVelocity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final filterController = ref.read(jobNewsFiltersProvider.notifier);
    final now = DateTime.now();
    final failed = errorMessage != null;
    final featured = failed ? null : feed.featuredAt(now);
    final latest = failed ? const <JobNews>[] : feed.latestAt(now);
    final regionOnly = filters.region != JobNewsFilters.all &&
        filters.preset == JobNewsFilters.all &&
        filters.query.trim().isEmpty;
    // Changing filters or results swaps the featured block with an animation.
    final resultsKey = '${filters.hashCode}|${feed.items.length}|'
        '${featured?.id ?? 0}|$failed';

    return SiratiRefreshIndicator(
      onRefresh: onRefresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: scrollVelocity.onNotification,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(),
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
                    title: l.jobNewsTitle,
                    showAvatar: false,
                    unreadCount: SessionCache.instance.unreadCount,
                    onNotifications: () => Navigator.of(context)
                        .pushNamed(AppRoutes.notifications),
                    onAvatarTap: () =>
                        Navigator.of(context).pushNamed(AppRoutes.settings),
                  ),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
                horizontalPadding, AppSpacing.sm, horizontalPadding, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (feed.offline) ...[
                    OfflineCacheBanner(english: english, surface: 'news'),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  MotionExpandSlot(
                    child: isReloading
                        ? Padding(
                            key: const ValueKey('jobs-reloading'),
                            padding: const EdgeInsets.only(top: 10, bottom: 2),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                minHeight: 3,
                                color: c.primaryInk,
                                backgroundColor: c.primaryLight,
                              ),
                            ),
                          )
                        : const SizedBox.shrink(
                            key: ValueKey('jobs-reload-idle'),
                          ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  JobSearchBar(
                    english: english,
                    controller: searchController,
                    onChanged: onSearchChanged,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  PresetChips(
                    english: english,
                    selectedPreset: filters.preset,
                    onSelected: filterController.setPreset,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  RegionChips(
                    selectedRegion: filters.region,
                    onSelected: filterController.setRegion,
                  ),
                  MotionExpandSlot(
                    child: filters.preset == 'matched'
                        ? Padding(
                            key: const ValueKey('jobs-matched-note'),
                            padding: const EdgeInsets.only(top: AppSpacing.sm),
                            child: MatchedPresetNote(
                              profile: feed.profile,
                              // Guests get the sign-in invitation from the route.
                              onSetJobTitle: () => Navigator.of(context)
                                  .pushNamed(AppRoutes.profile),
                            ),
                          )
                        : const SizedBox.shrink(
                            key: ValueKey('jobs-no-matched-note'),
                          ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AnimatedSwitcher(
                    duration: MotionSettings.reduce(context)
                        ? Duration.zero
                        : MotionDurations.medium,
                    switchInCurve: MotionCurves.enter,
                    switchOutCurve: MotionCurves.exit,
                    child: Column(
                      key: ValueKey(resultsKey),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (failed)
                          AppErrorState(
                            message: errorMessage!,
                            english: english,
                            onRetry: onRetry,
                            scrollable: false,
                          )
                        else if (featured != null) ...[
                          MotionReveal(
                            order: 0,
                            child: Builder(
                              builder: (cardContext) => FeaturedJobCard(
                                item: featured,
                                english: english,
                                enableHero: enableHero,
                                onTap: () => onOpenJob(
                                  featured,
                                  origin: ExpandOrigin.of(
                                    cardContext,
                                    radius: AppRadius.card,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                        ],
                        if (failed)
                          const SizedBox.shrink()
                        else if (feed.items.isEmpty)
                          EmptyJobNews(
                            english: english,
                            regionLabel: regionOnly
                                ? jobRegionLabel(l, filters.region)
                                : null,
                            onShowAllRegions: () =>
                                filterController.setRegion(JobNewsFilters.all),
                            onClearFilters:
                                filters.isActive ? onClearFilters : null,
                          )
                        else if (latest.isNotEmpty) ...[
                          Text(
                            l.jobsLatestPostings,
                            textAlign: TextAlign.start,
                            style: AppTextStyles.titleMd(context.sirati),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(horizontalPadding, 0,
                horizontalPadding, dashboardScrollEnd(context)),
            sliver: SliverList.builder(
              itemCount: latest.length,
              itemBuilder: (context, index) {
                final item = latest[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm + 2),
                  // +1: the featured card is reveal order 0.
                  child: MotionReveal(
                    order: index + 1,
                    child: FreshGlint(
                      id: 'job:${item.id}',
                      radius: AppRadius.card,
                      child: Builder(
                        builder: (cardContext) => JobNewsCard(
                          item: item,
                          english: english,
                          now: now,
                          enableHero: enableHero,
                          onTap: () => onOpenJob(
                            item,
                            origin: ExpandOrigin.of(cardContext,
                                radius: AppRadius.card),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      ),
    );
  }
}

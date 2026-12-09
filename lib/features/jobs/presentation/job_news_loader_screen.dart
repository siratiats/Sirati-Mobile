import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/jobs/application/job_news_controllers.dart';
import 'package:sirati/features/jobs/presentation/job_news_detail_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/job_news.dart';
import 'package:sirati/shared/services/mobile_content_service_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/empty_state.dart';
import 'package:sirati/shared/widgets/loading/branded_loader.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Deep-link entry for `job-news/:id` — uses an already-loaded job from the
/// active feed when available, otherwise fetches `/mobile/job-news/:id` and
/// renders [JobNewsDetailScreen].
class JobNewsLoaderScreen extends ConsumerStatefulWidget {
  const JobNewsLoaderScreen({
    super.key,
    required this.jobId,
    this.emphasizeTailorCv = false,
    this.embedded = false,
  });

  final int jobId;
  final bool emphasizeTailorCv;
  final bool embedded;

  @override
  ConsumerState<JobNewsLoaderScreen> createState() =>
      _JobNewsLoaderScreenState();
}

class _JobNewsLoaderScreenState extends ConsumerState<JobNewsLoaderScreen> {
  Future<JobNews>? _future;
  bool? _loadedEnglish;

  @override
  void didUpdateWidget(covariant JobNewsLoaderScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.jobId != widget.jobId) {
      _future = null;
      _loadedEnglish = null;
    }
  }

  JobNews? _findInMemory(bool english) {
    final feeds = [
      ref.read(jobNewsFeedProvider(english)).value,
      ref.read(homeLatestJobsProvider(english)).value,
    ];
    for (final feed in feeds) {
      if (feed == null) continue;
      for (final item in feed.items) {
        if (item.id == widget.jobId) return item;
      }
    }
    return null;
  }

  void _ensureFuture(bool english) {
    if (_future != null && _loadedEnglish == english) return;
    _loadedEnglish = english;
    final cached = _findInMemory(english);
    if (cached != null) {
      _future = Future<JobNews>.value(cached);
      return;
    }
    _future = _fetch(english);
  }

  Future<JobNews> _fetch(bool english) async {
    final data = await ref
        .read(mobileContentServiceProvider)
        .jobNewsItem(widget.jobId, english);
    final job = JobNews.fromJson(data);
    if (job.id <= 0 && job.title.trim().isEmpty) {
      throw const ApiException('Job not found', statusCode: 404);
    }
    return job;
  }

  Future<void> _retry(bool english, {required bool offline}) async {
    final next = _fetch(english);
    try {
      await next;
    } on ApiException catch (e) {
      if (offline && e.type == ApiErrorType.network) rethrow;
    } catch (_) {}
    if (mounted) {
      setState(() {
        _loadedEnglish = english;
        _future = next;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final english = AppLocale.isEnglish(context);
    final l = AppLocalizations.of(context);
    final reduce = MotionSettings.reduce(context);
    _ensureFuture(english);

    return FutureBuilder<JobNews>(
      future: _future,
      builder: (context, snapshot) {
        final Widget child;
        if (snapshot.hasData) {
          child = JobNewsDetailScreen(
            key: ValueKey('job-loader-data-${snapshot.data!.id}'),
            item: snapshot.data!,
            emphasizeTailorCv: widget.emphasizeTailorCv,
            embedded: widget.embedded,
          );
        } else if (snapshot.hasError) {
          final error = snapshot.error;
          final apiError = error is ApiException ? error : null;
          child = Scaffold(
            key: const ValueKey('job-loader-error'),
            backgroundColor: context.sirati.background,
            appBar: AppBar(
              automaticallyImplyLeading: !widget.embedded,
              title: Text(l.jobsDetailTitle),
            ),
            body: AppErrorState(
              english: english,
              message: apiError?.displayMessage ?? l.jobsLoadFailed,
              exception: apiError,
              onRetry: () => _retry(
                english,
                offline: apiError?.type == ApiErrorType.network,
              ),
              onOpenSaved: () => Navigator.pushNamed(context, AppRoutes.myCvs),
            ),
          );
        } else {
          child = Scaffold(
            key: const ValueKey('job-loader-loading'),
            backgroundColor: context.sirati.background,
            appBar: AppBar(
              automaticallyImplyLeading: !widget.embedded,
              title: Text(l.jobsDetailTitle),
            ),
            body: const Center(child: BrandedLoader()),
          );
        }

        if (reduce) return child;
        return AnimatedSwitcher(
          duration: MotionDurations.medium,
          switchInCurve: MotionCurves.enter,
          switchOutCurve: MotionCurves.exit,
          child: child,
        );
      },
    );
  }
}

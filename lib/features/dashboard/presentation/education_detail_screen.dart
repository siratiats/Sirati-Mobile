import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/services/mobile_content_service_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_app_bar.dart';
import 'package:sirati/shared/widgets/empty_state.dart';
import 'package:sirati/shared/widgets/language_toggle.dart';
import 'package:sirati/shared/widgets/loading/app_async_body.dart';
import 'package:sirati/shared/widgets/loading/app_skeleton.dart';
import 'package:sirati/shared/widgets/motion.dart';

class EducationDetailScreen extends ConsumerStatefulWidget {
  final int? id;
  final Map<String, dynamic> fallback;

  const EducationDetailScreen({super.key, this.id, required this.fallback});

  /// The card holding the article body, for tests.
  static const bodyCardKey = ValueKey('education-detail-body');

  /// The 3dp scroll-driven reading progress bar at the top of the screen.
  static const readingProgressKey = ValueKey('education-reading-progress');

  /// The deterministic estimated reading-time pill.
  static const readingTimeKey = ValueKey('education-reading-time');

  /// Deterministic reading-time estimate in minutes (~200 words/min, min 1)
  /// from [content]. Returns `null` when [content] is blank.
  static int? estimateReadingMinutes(String content) {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return null;
    final words =
        trimmed.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    if (words == 0) return null;
    return math.max(1, (words / 200).ceil());
  }

  /// Formats reading time with Latin digits (`~N min` in EN, `1 دقيقة` /
  /// `N دقائق` in AR).
  static String formatReadingTime(int minutes, {required bool english}) {
    final safe = math.max(1, minutes);
    if (english) return '~$safe min';
    return safe == 1 ? '1 دقيقة' : '$safe دقائق';
  }

  @override
  ConsumerState<EducationDetailScreen> createState() =>
      _EducationDetailScreenState();
}

class _EducationDetailScreenState extends ConsumerState<EducationDetailScreen> {
  Future<Map<String, dynamic>>? _future;
  bool? _loadedEnglish;
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<double> _readingProgress = ValueNotifier<double>(0.0);

  @override
  void dispose() {
    _scrollController.dispose();
    _readingProgress.dispose();
    super.dispose();
  }

  void _ensureFuture(bool english) {
    if (_future != null && _loadedEnglish == english) return;
    _loadedEnglish = english;
    final id = widget.id;
    _future = id == null
        ? Future.value(widget.fallback)
        : ref.read(mobileContentServiceProvider).educationContent(id, english);
  }

  void _retry(bool english) {
    _readingProgress.value = 0.0;
    setState(() {
      _loadedEnglish = null;
      _future = null;
    });
    _ensureFuture(english);
  }

  bool _handleScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final maxExtent = notification.metrics.maxScrollExtent;
    final next = maxExtent > 0
        ? (notification.metrics.pixels / maxExtent).clamp(0.0, 1.0)
        : 0.0;
    if ((next - _readingProgress.value).abs() > 0.001 ||
        next == 0.0 ||
        next == 1.0) {
      _readingProgress.value = next;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final english = AppLocale.isEnglish(context);
    _ensureFuture(english);

    // Detail page on the grouped grey pattern; the article is a white card.
    return GroupedSurface(
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: GlassAppBar(
          scrollController: _scrollController,
          title:
              Text(AppLocalizations.of(context).dashboardEducationDetailTitle),
          actions: const [
            Padding(
              padding: EdgeInsetsDirectional.only(end: 12),
              child: LanguageToggle(),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(3),
            child: _ReadingProgressBar(progress: _readingProgress),
          ),
        ),
        body: NotificationListener<ScrollNotification>(
          onNotification: _handleScroll,
          child: FutureBuilder<Map<String, dynamic>>(
            future: _future,
            builder: (context, snapshot) {
              return AppAsyncBody<Map<String, dynamic>>(
                snapshot: snapshot,
                english: english,
                onRetry: () => _retry(english),
                fallbackOnEmptyError: widget.fallback,
                errorMessage: (error) => error is ApiException
                    ? error.displayMessage
                    : AppLocalizations.of(context)
                        .dashboardEducationDetailLoadFailed,
                loading: const _EducationDetailSkeleton(),
                errorBuilder: (error, message) {
                  // Prefer list-card fallback when API fails but we navigated with data.
                  if (widget.fallback.isNotEmpty &&
                      (_text(widget.fallback['title']).isNotEmpty ||
                          _text(widget.fallback['body']).isNotEmpty)) {
                    return _DetailBody(
                      data: widget.fallback,
                      english: english,
                      controller: _scrollController,
                    );
                  }
                  return Padding(
                    padding: EdgeInsets.only(
                      top: MediaQuery.paddingOf(context).top,
                    ),
                    child: AppErrorState(
                      english: english,
                      message: message,
                      onRetry: () => _retry(english),
                      exception: error is ApiException ? error : null,
                    ),
                  );
                },
                builder: (data) => _DetailBody(
                  data: data,
                  english: english,
                  controller: _scrollController,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ReadingProgressBar extends StatelessWidget {
  const _ReadingProgressBar({required this.progress});

  final ValueNotifier<double> progress;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final reduce = MotionSettings.reduce(context);
    return RepaintBoundary(
      child: ValueListenableBuilder<double>(
        valueListenable: progress,
        builder: (context, value, _) {
          final clamped = value.clamp(0.0, 1.0);
          return SizedBox(
            height: 3,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: clamped),
              duration:
                  reduce ? Duration.zero : const Duration(milliseconds: 90),
              curve: MotionCurves.expoOut,
              builder: (context, animatedValue, _) {
                return LinearProgressIndicator(
                  key: EducationDetailScreen.readingProgressKey,
                  value: animatedValue,
                  minHeight: 3,
                  backgroundColor: c.separator,
                  valueColor: AlwaysStoppedAnimation<Color>(c.primary),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _DetailBody extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool english;
  final ScrollController controller;

  const _DetailBody({
    required this.data,
    required this.english,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final rawBody = _text(data['body']);
    final title =
        LocaleFormat.mixedTitle(_text(data['title']), english: english);
    final body = LocaleFormat.mixedBody(rawBody, english: english);
    final duration = _text(data['duration']);
    final role = _text(data['target_role']);
    final badge = _text(data['badge']);
    final readingMinutes =
        EducationDetailScreen.estimateReadingMinutes(rawBody);

    return ListView(
      controller: controller,
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        MediaQuery.paddingOf(context).top + AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: [
        MotionReveal(
          order: 0,
          child: Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            alignment: WrapAlignment.start,
            children: [
              if (badge.isNotEmpty) _Chip(label: badge),
              if (role.isNotEmpty) _Chip(label: role),
              if (duration.isNotEmpty) _Chip(label: duration),
              if (readingMinutes != null)
                _ReadingTimeChip(
                  key: EducationDetailScreen.readingTimeKey,
                  label: readingMinutes <= 1
                      ? l10n.educationReadingTimeOne
                      : l10n.educationReadingTimeMinutes(readingMinutes),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        MotionReveal(
          order: 1,
          child: Text(
            title.isEmpty
                ? AppLocalizations.of(context).dashboardUntitled
                : title,
            textAlign: TextAlign.start,
            style: AppTextStyles.titleLg(context.sirati)
                .copyWith(fontSize: 26, height: 1.35),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        MotionReveal(
          order: 2,
          child: Container(
            key: EducationDetailScreen.bodyCardKey,
            padding: const EdgeInsets.all(AppSpacing.lg),
            // Borderless, unshadowed page fill (white on the grouped page).
            decoration: BoxDecoration(
              color: PageSurface.fillOf(context),
              borderRadius: AppRadius.cardAll,
            ),
            child: Text(
              body.isEmpty
                  ? AppLocalizations.of(context)
                      .dashboardEducationDetailNoContent
                  : body,
              textAlign: TextAlign.start,
              style: AppTextStyles.bodyMd(context.sirati).copyWith(
                fontSize: 16.5,
                height: 1.75,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ReadingTimeChip extends StatelessWidget {
  const _ReadingTimeChip({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: c.primaryLight,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.schedule_rounded,
            size: 14,
            color: c.primaryInk,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                // Gated chip pair: primaryInk on primaryLight.
                color: c.primaryInk,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EducationDetailSkeleton extends StatelessWidget {
  const _EducationDetailSkeleton();

  @override
  Widget build(BuildContext context) {
    return AppSkeletonScope(
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          MediaQuery.paddingOf(context).top + AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: const [
          Row(
            children: [
              AppSkeleton(width: 72, height: 28, radius: 999),
              SizedBox(width: AppSpacing.xs),
              AppSkeleton(width: 96, height: 28, radius: 999),
              SizedBox(width: AppSpacing.xs),
              AppSkeleton(width: 80, height: 28, radius: 999),
            ],
          ),
          SizedBox(height: AppSpacing.xl),
          AppSkeleton(height: 28),
          SizedBox(height: AppSpacing.xs),
          AppSkeleton(width: 220, height: 28),
          SizedBox(height: AppSpacing.md),
          AppSkeleton(height: 220, radius: AppRadius.card),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;

  const _Chip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: context.sirati.primaryLight,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          // Gated chip pair: primaryInk on primaryLight.
          color: context.sirati.primaryInk,
        ),
      ),
    );
  }
}

String _text(dynamic value) => value?.toString().trim() ?? '';

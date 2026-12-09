import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/cv_builder/presentation/generated_cv_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/services/cv_api_service_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/empty_state.dart';
import 'package:sirati/shared/widgets/loading/branded_loader.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Deep-link entry for `/cv/:id` — loads the CV then shows the real screen.
class GeneratedCvLoaderScreen extends ConsumerStatefulWidget {
  final int cvId;

  const GeneratedCvLoaderScreen({super.key, required this.cvId});

  @override
  ConsumerState<GeneratedCvLoaderScreen> createState() =>
      _GeneratedCvLoaderScreenState();
}

class _GeneratedCvLoaderScreenState
    extends ConsumerState<GeneratedCvLoaderScreen> {
  late Future<GeneratedCv> _future;

  @override
  void initState() {
    super.initState();
    _future = ref.read(cvApiServiceProvider).getGeneratedCv(widget.cvId);
  }

  /// Fetches before swapping the future so the offline screen's automatic
  /// retries don't flash the loader. While still offline the error is
  /// rethrown to [OfflineView], which stays up and tries again later.
  Future<void> _retry({required bool offline}) async {
    final next = ref.read(cvApiServiceProvider).getGeneratedCv(widget.cvId);
    try {
      await next;
    } on ApiException catch (e) {
      if (offline && e.type == ApiErrorType.network) rethrow;
    } catch (_) {}
    if (mounted) setState(() => _future = next);
  }

  @override
  Widget build(BuildContext context) {
    final english = AppLocale.isEnglish(context);
    final reduce = MotionSettings.reduce(context);
    return FutureBuilder<GeneratedCv>(
      future: _future,
      builder: (context, snapshot) {
        final Widget child;
        if (snapshot.hasData) {
          child = GeneratedCvScreen(
            key: ValueKey('cv-loader-data-${snapshot.data!.id}'),
            generatedCv: snapshot.data!,
          );
        } else if (snapshot.hasError) {
          final error = snapshot.error;
          final apiError = error is ApiException ? error : null;
          child = Scaffold(
            key: const ValueKey('cv-loader-error'),
            backgroundColor: context.sirati.background,
            appBar: AppBar(),
            body: AppErrorState(
              english: english,
              message: apiError?.displayMessage ??
                  AppLocalizations.of(context).cvOpenFailed,
              exception: apiError,
              onRetry: () => _retry(
                offline: apiError?.type == ApiErrorType.network,
              ),
              onOpenSaved: () => Navigator.pushNamed(context, AppRoutes.myCvs),
            ),
          );
        } else {
          child = Scaffold(
            key: const ValueKey('cv-loader-loading'),
            backgroundColor: context.sirati.background,
            appBar: AppBar(),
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

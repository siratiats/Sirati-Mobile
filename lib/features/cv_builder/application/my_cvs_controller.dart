import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/features/cv_builder/domain/cv_list.dart';
import 'package:sirati/shared/models/cv_export_state.dart';
import 'package:sirati/shared/services/cv_api_service.dart';
import 'package:sirati/shared/services/cv_api_service_provider.dart';
import 'package:sirati/shared/services/mobile_content_service.dart';
import 'package:sirati/shared/services/mobile_content_service_provider.dart';

/// The user's saved CVs, keyed by UI language.
///
/// The first load may be served from cache; every later load bypasses it.
final myCvsProvider =
    AsyncNotifierProvider.autoDispose.family<MyCvsController, CvList, bool>(
  MyCvsController.new,
  // The screen has an explicit Retry; don't silently hammer a failing API.
  retry: (_, __) => null,
);

class MyCvsController extends AsyncNotifier<CvList> {
  MyCvsController(this.english);

  final bool english;
  bool _loadedOnce = false;
  bool _loadingMore = false;
  final _deleting = <int>{};

  @override
  Future<CvList> build() async {
    final force = _loadedOnce;
    _loadedOnce = true;
    final data = await ref
        .read(mobileContentServiceProvider)
        .myCvs(english, force: force);
    return CvList.fromPayload(data, english: english);
  }

  /// Fetches the next page of CVs when [CvList.hasMore] is true.
  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || _loadingMore) return;
    _loadingMore = true;
    try {
      final data = await ref
          .read(mobileContentServiceProvider)
          .myCvsPage(english, page: current.currentPage + 1);
      if (!ref.mounted) return;
      final latest = state.value;
      if (latest == null || latest.currentPage != current.currentPage) return;
      state = AsyncData(
        latest.appendPage(CvList.fromPayload(data, english: english)),
      );
    } catch (_) {
      // Keep the already loaded items visible on transient load-more errors.
    } finally {
      _loadingMore = false;
    }
  }

  /// Deletes [id] on the server, removes it from the list immediately, then
  /// refetches. A second call for an id already being deleted is ignored.
  /// Throws the API error so the caller can report it.
  Future<void> delete(int id) async {
    if (!_deleting.add(id)) return;
    try {
      await ref.read(cvApiServiceProvider).deleteGeneratedCv(id);
      MobileContentService.invalidateCvRelated();
      if (!ref.mounted) return;
      final current = state.value;
      if (current != null) state = AsyncData(current.without(id));
      ref.invalidateSelf();
    } finally {
      _deleting.remove(id);
    }
  }
}

/// Re-fetches (bypassing the cache) and completes once new data or an error
/// is in. Errors surface through the provider state.
Future<void> refreshMyCvs(WidgetRef ref, {required bool english}) async {
  try {
    final next = ref.refresh(myCvsProvider(english).future);
    await next;
  } catch (_) {}
}

/// Thrown by [resolveCvPdfUrl] when the fresh server record reports that the
/// CV is not ready for export, so callers explain the gap in-app instead of
/// opening an error page in an external browser.
class CvNotReadyForExportException implements Exception {
  const CvNotReadyForExportException(this.export);

  final CvExportState export;
}

/// The PDF link to open for a saved CV in [templateSlug].
///
/// Prefers a fresh link from the CV record [id] (links can expire) and
/// respects a fresh `export.ready == false` verdict by throwing
/// [CvNotReadyForExportException]. Rethrows blocking [ApiException]s
/// (offline, timeout, 401/403 auth, 402 subscription, 429 rate-limit) instead
/// of launching a dead external URL; falls back to [storedUrl] only for
/// malformed/unknown failures or empty fresh URLs.
Future<String> resolveCvPdfUrl(
  CvApiService api, {
  required int? id,
  required String storedUrl,
  String? templateSlug,
}) async {
  if (id != null && id > 0) {
    try {
      final cv = await api.getGeneratedCv(id);
      final export = cv.export;
      if (export != null && !export.ready) {
        throw CvNotReadyForExportException(export);
      }
      final url = api.pdfUrlForTemplate(cv, templateSlug);
      if (url.isNotEmpty) return url;
    } on CvNotReadyForExportException {
      rethrow;
    } on ApiException {
      rethrow;
    } catch (_) {
      // Malformed link or non-API error: try the stored one.
    }
  }
  return withTemplateParam(storedUrl, templateSlug);
}

/// [resolveCvPdfUrl] for a row of the My CVs list.
Future<String> resolveCvDownloadUrl(
  CvApiService api,
  CvListItem item, {
  String? templateSlug,
}) =>
    resolveCvPdfUrl(
      api,
      id: item.id,
      storedUrl: item.storedPdfUrl,
      templateSlug: templateSlug,
    );

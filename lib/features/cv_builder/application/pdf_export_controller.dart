import 'dart:async';
import 'dart:collection';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sirati/core/network/api_client.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/features/cv_builder/domain/export_file_namer.dart';
import 'package:sirati/shared/models/cv_template.dart';
import 'package:sirati/shared/models/generated_cv.dart';

enum ExportStatus {
  idle,
  downloading,
  ready,
  error,

  /// The server answered 402: exporting needs a subscription.
  premiumLocked,

  /// The server answered 2xx with something that is not a PDF.
  notPdf,
}

/// Hands files to the platform share sheet. [fileNameOverrides] names
/// in-memory files (cross_file ignores their own name off the web).
typedef ShareFiles = Future<void> Function(
  List<XFile> files, {
  required List<String> fileNameOverrides,
  String? text,
  String? subject,
  Rect? sharePositionOrigin,
});

Future<void> _systemShare(
  List<XFile> files, {
  required List<String> fileNameOverrides,
  String? text,
  String? subject,
  Rect? sharePositionOrigin,
}) =>
    Share.shareXFiles(
      files,
      fileNameOverrides: fileNameOverrides,
      text: text,
      subject: subject,
      sharePositionOrigin: sharePositionOrigin,
    );

/// The share sheet; tests replace it to inspect the shared file.
final pdfShareProvider = Provider<ShareFiles>((ref) => _systemShare);

/// Whether [bytes] start with the PDF header (`%PDF-`).
bool isPdfBytes(List<int> bytes) =>
    bytes.length >= 5 &&
    bytes[0] == 0x25 &&
    bytes[1] == 0x50 &&
    bytes[2] == 0x44 &&
    bytes[3] == 0x46 &&
    bytes[4] == 0x2D;

class PdfExportState {
  final ExportStatus status;
  final double progress;
  final Uint8List? pdfBytes;
  final String filename;
  final ApiException? apiError;

  const PdfExportState({
    required this.status,
    required this.progress,
    required this.pdfBytes,
    required this.filename,
    this.apiError,
  });

  PdfExportState copyWith({
    ExportStatus? status,
    double? progress,
    Uint8List? pdfBytes,
    bool clearBytes = false,
    ApiException? apiError,
    bool clearError = false,
  }) {
    return PdfExportState(
      status: status ?? this.status,
      progress: progress ?? this.progress,
      pdfBytes: clearBytes ? null : (pdfBytes ?? this.pdfBytes),
      filename: filename,
      apiError: clearError ? null : (apiError ?? this.apiError),
    );
  }
}

/// Downloads a generated CV's PDF in the CV's own language and shares it.
/// Only bytes with a PDF header are ever kept, cached, or shared.
class PdfExportController extends ChangeNotifier {
  static const int maxCacheBytes = 20 * 1024 * 1024;
  static final LinkedHashMap<String, Uint8List> _pdfCache =
      LinkedHashMap<String, Uint8List>();
  static int _cachedBytesTotal = 0;
  static int _cacheGeneration = 0;

  /// Clears all cached PDF bytes (e.g. on logout or account deletion) and
  /// invalidates any in-flight export so late responses cannot repopulate PII.
  static void clearCache() {
    _cacheGeneration++;
    _pdfCache.clear();
    _cachedBytesTotal = 0;
  }

  @visibleForTesting
  static int get cachedBytesTotal => _cachedBytesTotal;

  @visibleForTesting
  static int get cachedEntryCount => _pdfCache.length;

  static Uint8List? _cacheGet(String key) {
    final bytes = _pdfCache.remove(key);
    if (bytes == null) return null;
    if (!isPdfBytes(bytes)) {
      _cachedBytesTotal -= bytes.length;
      return null;
    }
    _pdfCache[key] = bytes;
    return bytes;
  }

  static void _cachePut(String key, Uint8List bytes) {
    if (!isPdfBytes(bytes) || bytes.length > maxCacheBytes) return;

    final existing = _pdfCache.remove(key);
    if (existing != null) {
      _cachedBytesTotal -= existing.length;
    }

    while (_pdfCache.isNotEmpty &&
        _cachedBytesTotal + bytes.length > maxCacheBytes) {
      final oldestKey = _pdfCache.keys.first;
      final removed = _pdfCache.remove(oldestKey);
      if (removed != null) {
        _cachedBytesTotal -= removed.length;
      }
    }

    _pdfCache[key] = bytes;
    _cachedBytesTotal += bytes.length;
  }

  final ApiClient _apiClient;
  final GeneratedCv _cv;
  final CvTemplate? _template;
  final ShareFiles _share;
  late PdfExportState _state;
  bool _disposed = false;
  Future<bool>? _inFlightExport;
  Future<bool>? _inFlightShare;

  /// A null [template] lets the server use its default design.
  PdfExportController({
    required ApiClient apiClient,
    required GeneratedCv cv,
    CvTemplate? template,
    ShareFiles? share,
  })  : _apiClient = apiClient,
        _cv = cv,
        _template = template,
        _share = share ?? _systemShare {
    _state = PdfExportState(
      status: ExportStatus.idle,
      progress: 0.0,
      pdfBytes: null,
      filename: ExportFileNamer.formatFilename(
        fullName: cv.fullName,
        targetJobTitle: cv.targetJobTitle,
        language: cv.language,
      ),
    );
  }

  PdfExportState get state => _state;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _set(PdfExportState state) {
    if (_disposed) return;
    _state = state;
    notifyListeners();
  }

  String get _downloadPath => Uri(
        path: '/generated-cvs/${_cv.id}/download',
        queryParameters: {
          if (_template case final template?) 'template': template.slug,
          'language': _cv.language,
        },
      ).toString();

  Future<bool> exportPdf({
    bool Function()? isStillActive,
    String? cacheKey,
  }) {
    if (_disposed) return Future.value(false);
    final existing = _inFlightExport;
    if (existing != null) return existing;

    if (isStillActive != null && !isStillActive()) {
      return Future.value(false);
    }

    if (cacheKey != null) {
      final cached = _cacheGet(cacheKey);
      if (cached != null) {
        _set(_state.copyWith(
          status: ExportStatus.ready,
          progress: 1.0,
          pdfBytes: cached,
          clearError: true,
        ));
        return Future.value(true);
      }
    }

    late final Future<bool> future;
    future = _runExport(
      isStillActive: isStillActive,
      cacheKey: cacheKey,
    ).whenComplete(() {
      if (identical(_inFlightExport, future)) {
        _inFlightExport = null;
      }
    });
    _inFlightExport = future;
    return future;
  }

  Future<bool> _runExport({
    bool Function()? isStillActive,
    String? cacheKey,
  }) async {
    final gen = _cacheGeneration;
    var requestDone = false;
    bool isCancelledOrStale() =>
        _disposed ||
        gen != _cacheGeneration ||
        (isStillActive != null && !isStillActive());

    _set(_state.copyWith(
      status: ExportStatus.downloading,
      progress: 0.0,
      clearBytes: true,
      clearError: true,
    ));

    try {
      final bytes = await _apiClient.getBytes(
        _downloadPath,
        receiveTimeout: const Duration(seconds: 90),
        onReceiveProgress: (received, total) {
          if (total > 0 && !requestDone && !isCancelledOrStale()) {
            _set(_state.copyWith(
              progress: (received / total).clamp(0.0, 1.0),
            ));
          }
        },
      );
      if (isCancelledOrStale()) {
        _set(_state.copyWith(
          status: ExportStatus.idle,
          progress: 0.0,
          clearBytes: true,
          clearError: true,
        ));
        return false;
      }
      if (!isPdfBytes(bytes)) {
        _set(_state.copyWith(
          status: ExportStatus.notPdf,
          clearError: true,
        ));
        return false;
      }

      final pdfBytes = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
      if (cacheKey != null && gen == _cacheGeneration) {
        _cachePut(cacheKey, pdfBytes);
      }

      _set(_state.copyWith(
        status: ExportStatus.ready,
        progress: 1.0,
        pdfBytes: pdfBytes,
        clearError: true,
      ));
      return true;
    } on ApiException catch (e) {
      if (isCancelledOrStale()) {
        _set(_state.copyWith(
          status: ExportStatus.idle,
          progress: 0.0,
          clearBytes: true,
          clearError: true,
        ));
        return false;
      }
      _set(_state.copyWith(
        status: e.statusCode == 402
            ? ExportStatus.premiumLocked
            : ExportStatus.error,
        apiError: e,
      ));
      return false;
    } catch (_) {
      if (isCancelledOrStale()) {
        _set(_state.copyWith(
          status: ExportStatus.idle,
          progress: 0.0,
          clearBytes: true,
          clearError: true,
        ));
        return false;
      }
      _set(_state.copyWith(
        status: ExportStatus.error,
        clearError: true,
      ));
      return false;
    } finally {
      requestDone = true;
    }
  }

  /// Downloads the PDF if needed and opens the share sheet with it.
  /// False when there was no PDF to share ([state] says why) or when
  /// [isStillActive] returns false after download completes.
  Future<bool> sharePdf({
    Rect? sharePositionOrigin,
    bool Function()? isStillActive,
    String? cacheKey,
  }) {
    if (_disposed) return Future.value(false);
    final existing = _inFlightShare;
    if (existing != null) return existing;

    late final Future<bool> future;
    future = _runShare(
      sharePositionOrigin: sharePositionOrigin,
      isStillActive: isStillActive,
      cacheKey: cacheKey,
    ).whenComplete(() {
      if (identical(_inFlightShare, future)) {
        _inFlightShare = null;
      }
    });
    _inFlightShare = future;
    return future;
  }

  Future<bool> _runShare({
    Rect? sharePositionOrigin,
    bool Function()? isStillActive,
    String? cacheKey,
  }) async {
    if (_disposed || (isStillActive != null && !isStillActive())) {
      return false;
    }

    if (_state.pdfBytes == null &&
        !await exportPdf(
          isStillActive: isStillActive,
          cacheKey: cacheKey,
        )) {
      return false;
    }

    if (_disposed || (isStillActive != null && !isStillActive())) {
      return false;
    }

    final bytes = _state.pdfBytes;
    if (bytes == null || !isPdfBytes(bytes)) return false;

    await _share(
      [
        XFile.fromData(bytes,
            name: _state.filename, mimeType: 'application/pdf')
      ],
      fileNameOverrides: [_state.filename],
      text: _cv.fullName,
      subject: _state.filename,
      sharePositionOrigin: sharePositionOrigin,
    );
    return true;
  }
}

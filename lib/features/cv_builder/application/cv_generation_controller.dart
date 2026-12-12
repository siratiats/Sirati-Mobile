import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/utils/idempotency_key.dart';
import 'package:sirati/features/cv_builder/domain/cv_form_data.dart';
import 'package:sirati/shared/models/ai_status.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/services/cv_api_service_provider.dart';
import 'package:sirati/shared/services/mobile_content_service.dart';

sealed class CvGenerationOutcome {
  const CvGenerationOutcome();
}

/// The CV record exists. [timedOut] means AI is still running server-side;
/// [aiFailed] means the server fell back to a non-AI version.
final class CvGenerated extends CvGenerationOutcome {
  const CvGenerated({required this.cv, required this.timedOut});

  final GeneratedCv cv;
  final bool timedOut;

  bool get aiFailed => cv.aiStatus == AiStatus.failed;
}

/// Cancelled by the user, superseded by a newer submit, or the screen left.
final class CvGenerationCancelled extends CvGenerationOutcome {
  const CvGenerationCancelled();
}

final class CvGenerationFailed extends CvGenerationOutcome {
  const CvGenerationFailed(this.error);

  final Object error;
}

typedef CvCancelResult = ({
  bool refunded,
  bool cancelledOnServer,
  GeneratedCv? cv,
});

/// `true` while a create/update + poll cycle is running.
final cvGenerationControllerProvider =
    NotifierProvider.autoDispose<CvGenerationController, bool>(
  CvGenerationController.new,
);

class CvGenerationController extends Notifier<bool> {
  int _requestGen = 0;

  /// Reused across retries of the exact same create payload so a network retry
  /// cannot produce a duplicate CV server-side; rotated on payload edits and
  /// cleared only once the generation outcome is final (non-pending) or
  /// confirmed cancelled/discarded.
  String? _idempotencyKey;
  String? _idempotencyFingerprint;
  int? _createdCvId;
  int? _activeEditCvId;

  @visibleForTesting
  int? get createdCvId => _createdCvId;

  @override
  bool build() => false;

  /// Clears any pending create-mode idempotency state (e.g. explicit discard).
  void discardPending() {
    _idempotencyKey = null;
    _idempotencyFingerprint = null;
    _createdCvId = null;
  }

  void cancel() {
    unawaited(cancelGeneration());
  }

  /// Cancels the active client wait immediately and best-effort notifies the
  /// server (`POST /generated-cvs/{id}/cancel`) without blocking indefinitely
  /// when offline.
  Future<CvCancelResult> cancelGeneration() async {
    _requestGen++;
    state = false;
    final wasEdit = _activeEditCvId != null;
    final cvId = _activeEditCvId ?? _createdCvId;
    _activeEditCvId = null;
    if (cvId == null) {
      return (refunded: false, cancelledOnServer: false, cv: null);
    }
    final api = ref.read(cvApiServiceProvider);
    try {
      final result =
          await api.cancelGeneratedCv(cvId).timeout(const Duration(seconds: 6));
      final confirmed =
          result.refunded || result.cv.aiStatus == AiStatus.cancelled;
      if (!wasEdit && (confirmed || !AiStatus.isPending(result.cv.aiStatus))) {
        if (_createdCvId == cvId) {
          discardPending();
        }
      }
      MobileContentService.invalidateCvRelated();
      return (
        refunded: result.refunded,
        cancelledOnServer: confirmed,
        cv: result.cv,
      );
    } catch (_) {
      // Offline or transient failure: preserve _createdCvId / _idempotencyKey
      // so a subsequent retry resumes instead of creating a duplicate CV.
      return (refunded: false, cancelledOnServer: false, cv: null);
    }
  }

  /// Creates a CV, or updates [editingId] when set, then polls the AI job.
  /// [onStatus] receives each AI status for the progress overlay.
  Future<CvGenerationOutcome> submit({
    required CvFormData data,
    int? editingId,
    required bool Function() isCancelled,
    bool Function()? isPaused,
    void Function(String aiStatus)? onStatus,
  }) async {
    final api = ref.read(cvApiServiceProvider);
    final requestId = ++_requestGen;
    state = true;
    _activeEditCvId = editingId;

    bool superseded() =>
        !ref.mounted || isCancelled() || requestId != _requestGen;

    try {
      final payload = data.toPayload();
      final GeneratedCv initialCv;
      if (editingId != null) {
        initialCv = await api.updateGeneratedCv(editingId, payload);
      } else {
        final fingerprint = jsonEncode(payload);
        if (_idempotencyFingerprint != fingerprint) {
          _idempotencyKey = newIdempotencyKey();
          _idempotencyFingerprint = fingerprint;
          _createdCvId = null;
        } else {
          _idempotencyKey ??= newIdempotencyKey();
        }
        if (_createdCvId != null) {
          initialCv = await api.getGeneratedCv(_createdCvId!);
        } else {
          final created =
              await api.generateCv(payload, idempotencyKey: _idempotencyKey);
          if (!superseded()) {
            _createdCvId = created.id;
          }
          initialCv = created;
        }
      }
      if (superseded()) return const CvGenerationCancelled();
      onStatus?.call(initialCv.aiStatus);

      final poll = await api.pollGeneratedCv(
        initialCv,
        isCancelled: superseded,
        isPaused: isPaused,
        onProgress: (value) => onStatus?.call(value.aiStatus),
      );
      if (poll.cancelled || superseded()) return const CvGenerationCancelled();

      if (editingId == null && !AiStatus.isPending(poll.value.aiStatus)) {
        discardPending();
      }
      MobileContentService.invalidateCvRelated();
      return CvGenerated(cv: poll.value, timedOut: poll.timedOut);
    } catch (error) {
      if (superseded()) return const CvGenerationCancelled();
      return CvGenerationFailed(error);
    } finally {
      if (_activeEditCvId == editingId) _activeEditCvId = null;
      if (ref.mounted && requestId == _requestGen) state = false;
    }
  }

  /// Retries AI generation on an existing [cvId] without creating a new CV.
  Future<CvGenerationOutcome> retryAi(
    int cvId, {
    required bool Function() isCancelled,
    bool Function()? isPaused,
    void Function(String aiStatus)? onStatus,
  }) async {
    final api = ref.read(cvApiServiceProvider);
    final requestId = ++_requestGen;
    state = true;
    _activeEditCvId = cvId;

    bool superseded() =>
        !ref.mounted || isCancelled() || requestId != _requestGen;

    try {
      final retried = await api.retryGeneratedCv(cvId);
      if (superseded()) return const CvGenerationCancelled();
      onStatus?.call(retried.aiStatus);

      final poll = await api.pollGeneratedCv(
        retried,
        isCancelled: superseded,
        isPaused: isPaused,
        onProgress: (value) => onStatus?.call(value.aiStatus),
      );
      if (poll.cancelled || superseded()) return const CvGenerationCancelled();

      if (_createdCvId == cvId && !AiStatus.isPending(poll.value.aiStatus)) {
        discardPending();
      }
      MobileContentService.invalidateCvRelated();
      return CvGenerated(cv: poll.value, timedOut: poll.timedOut);
    } catch (error) {
      if (superseded()) return const CvGenerationCancelled();
      return CvGenerationFailed(error);
    } finally {
      if (_activeEditCvId == cvId) _activeEditCvId = null;
      if (ref.mounted && requestId == _requestGen) state = false;
    }
  }
}

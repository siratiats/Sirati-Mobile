import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/features/cv_builder/application/my_cvs_controller.dart';
import 'package:sirati/features/dashboard/presentation/home/home_latest_cv_section.dart';
import 'package:sirati/features/improve_cv/data/improve_cv_repository.dart';
import 'package:sirati/features/improve_cv/domain/improve_cv_session.dart';
import 'package:sirati/shared/services/mobile_content_service.dart';

enum ImproveCvStep { upload, review }

/// Immutable UI state for the "Improve Your CV" (حسّن سيرتك) stepper.
@immutable
class ImproveCvState {
  const ImproveCvState({
    this.step = ImproveCvStep.upload,
    this.session,
    this.selectedKeys = const {},
    this.confirmedFactKeys = const {},
    this.uploading = false,
    this.refreshing = false,
    this.applying = false,
    this.error,
    this.nudgeDocx = false,
    this.applyResult,
  });

  final ImproveCvStep step;
  final ImproveCvSession? session;
  final Set<String> selectedKeys;
  final Set<String> confirmedFactKeys;
  final bool uploading;
  final bool refreshing;
  final bool applying;
  final Object? error;

  /// True when the server rejected a scanned/unreadable PDF and nudges DOCX.
  final bool nudgeDocx;
  final ImproveCvApplyResult? applyResult;

  int get selectedCount => selectedKeys.length;

  int get projectedScore {
    final s = session;
    if (s == null) return 0;
    return s.projectedScoreFor(selectedKeys);
  }

  int get projectedDelta {
    final s = session;
    if (s == null) return 0;
    return (projectedScore - s.baselineScore).clamp(0, 100);
  }

  ImproveCvState copyWith({
    ImproveCvStep? step,
    ImproveCvSession? session,
    bool clearSession = false,
    Set<String>? selectedKeys,
    Set<String>? confirmedFactKeys,
    bool? uploading,
    bool? refreshing,
    bool? applying,
    Object? error,
    bool clearError = false,
    bool? nudgeDocx,
    ImproveCvApplyResult? applyResult,
    bool clearApplyResult = false,
  }) {
    return ImproveCvState(
      step: step ?? this.step,
      session: clearSession ? null : (session ?? this.session),
      selectedKeys: selectedKeys ?? this.selectedKeys,
      confirmedFactKeys: confirmedFactKeys ?? this.confirmedFactKeys,
      uploading: uploading ?? this.uploading,
      refreshing: refreshing ?? this.refreshing,
      applying: applying ?? this.applying,
      error: clearError ? null : (error ?? this.error),
      nudgeDocx: nudgeDocx ?? this.nudgeDocx,
      applyResult: clearApplyResult ? null : (applyResult ?? this.applyResult),
    );
  }
}

class ImproveCvController extends Notifier<ImproveCvState> {
  int _sessionGen = 0;
  int _idemSeq = 0;
  String? _pendingApplyFingerprint;
  String? _pendingApplyIdempotencyKey;

  @override
  ImproveCvState build() => const ImproveCvState();

  ImproveCvRepository get _repo => ref.read(improveCvRepositoryProvider);

  void clearError() {
    if (state.error == null && !state.nudgeDocx) return;
    state = state.copyWith(clearError: true, nudgeDocx: false);
  }

  /// Uploads a CV file (or text / analysisId) and transitions to Step 2.
  Future<bool> startSession({
    http.MultipartFile? resumeFile,
    String? resumeText,
    int? analysisId,
    String? targetJobTitle,
    String? language,
  }) async {
    if (state.uploading) return false;
    final gen = ++_sessionGen;
    state = state.copyWith(
      uploading: true,
      clearError: true,
      nudgeDocx: false,
      clearApplyResult: true,
    );

    try {
      final session = await _repo.createSession(
        resumeFile: resumeFile,
        resumeText: resumeText,
        analysisId: analysisId,
        targetJobTitle: targetJobTitle,
        language: language,
      );
      if (!ref.mounted || gen != _sessionGen) return false;
      final defaultSelected = {
        for (final s in session.suggestions)
          if (!s.locked && !s.requiresFactConfirmation) s.key,
      };
      state = state.copyWith(
        step: ImproveCvStep.review,
        session: session,
        selectedKeys: defaultSelected,
        confirmedFactKeys: const {},
        uploading: false,
        clearError: true,
        nudgeDocx: false,
      );
      return true;
    } catch (e) {
      if (!ref.mounted || gen != _sessionGen) return false;
      final isScannedPdf = e is ApiException &&
          e.code == 'SCANNED_OR_UNREADABLE_PDF';
      state = state.copyWith(
        uploading: false,
        error: e,
        nudgeDocx: isScannedPdf,
      );
      return false;
    }
  }

  /// Re-fetches the active session (e.g. after upgrading to Premium so newly
  /// unlocked suggestions appear immediately).
  Future<void> refreshSession() async {
    final current = state.session;
    if (current == null || state.refreshing || state.applying) return;
    final gen = _sessionGen;
    final previouslyLocked = {
      for (final s in current.suggestions)
        if (s.locked) s.key,
    };
    state = state.copyWith(refreshing: true, clearError: true);
    try {
      final updated = await _repo.fetchSession(
        current.analysisId,
        language: current.language,
      );
      if (!ref.mounted ||
          gen != _sessionGen ||
          state.step != ImproveCvStep.review ||
          state.session?.analysisId != current.analysisId) {
        return;
      }

      final validByKey = {
        for (final s in updated.suggestions) s.key: s,
      };
      final nextSelected = <String>{
        for (final key in state.selectedKeys)
          if (validByKey[key] != null && !validByKey[key]!.locked) key,
      };
      final nextConfirmed = <String>{
        for (final key in state.confirmedFactKeys)
          if (validByKey[key] != null &&
              !validByKey[key]!.locked &&
              validByKey[key]!.requiresFactConfirmation &&
              nextSelected.contains(key))
            key,
      };
      // Only auto-select suggestions that were previously locked and just unlocked.
      for (final s in updated.suggestions) {
        if (!s.locked &&
            !s.requiresFactConfirmation &&
            previouslyLocked.contains(s.key)) {
          nextSelected.add(s.key);
        }
      }

      state = state.copyWith(
        session: updated,
        selectedKeys: nextSelected,
        confirmedFactKeys: nextConfirmed,
        refreshing: false,
      );
    } catch (e) {
      if (!ref.mounted || gen != _sessionGen) return;
      state = state.copyWith(refreshing: false, error: e);
    }
  }

  void toggleSuggestion(String key) {
    final session = state.session;
    if (session == null || state.applying || state.refreshing) return;
    final match =
        session.suggestions.where((s) => s.key == key).firstOrNull;
    if (match == null) return;

    final nextSelected = Set<String>.from(state.selectedKeys);
    final nextConfirmed = Set<String>.from(state.confirmedFactKeys);
    if (nextSelected.contains(key)) {
      nextSelected.remove(key);
      nextConfirmed.remove(key);
    } else {
      final confirmed = state.confirmedFactKeys.contains(key);
      if (!match.canSelect(factConfirmed: confirmed)) return;
      nextSelected.add(key);
    }
    state = state.copyWith(
      selectedKeys: nextSelected,
      confirmedFactKeys: nextConfirmed,
      clearError: true,
    );
  }

  void setFactConfirmed(String key, bool confirmed) {
    final session = state.session;
    if (session == null || state.applying || state.refreshing) return;
    final match =
        session.suggestions.where((s) => s.key == key).firstOrNull;
    if (match == null || match.locked || !match.requiresFactConfirmation) {
      return;
    }

    final nextConfirmed = Set<String>.from(state.confirmedFactKeys);
    final nextSelected = Set<String>.from(state.selectedKeys);
    if (confirmed) {
      nextConfirmed.add(key);
      nextSelected.add(key);
    } else {
      nextConfirmed.remove(key);
      nextSelected.remove(key);
    }
    state = state.copyWith(
      confirmedFactKeys: nextConfirmed,
      selectedKeys: nextSelected,
      clearError: true,
    );
  }

  void backToUpload() {
    if (state.applying) return;
    _sessionGen++;
    _pendingApplyFingerprint = null;
    _pendingApplyIdempotencyKey = null;
    state = state.copyWith(
      step: ImproveCvStep.upload,
      refreshing: false,
      clearError: true,
    );
  }

  /// Applies the selected suggestions and returns the created [ImproveCvApplyResult].
  Future<ImproveCvApplyResult?> applySelected({
    String? template,
    String? language,
  }) async {
    final session = state.session;
    if (session == null || state.applying || state.refreshing) return null;
    final gen = _sessionGen;

    final selected = (state.selectedKeys.toList()..sort());
    final confirmed = (state.confirmedFactKeys
            .intersection(state.selectedKeys)
            .toList()
          ..sort());
    final effectiveLanguage = language ?? session.language;
    final fingerprint =
        '${session.analysisId}|${selected.join(',')}|${confirmed.join(',')}|${template ?? ''}|$effectiveLanguage';
    if (_pendingApplyFingerprint != fingerprint ||
        _pendingApplyIdempotencyKey == null) {
      _pendingApplyFingerprint = fingerprint;
      _pendingApplyIdempotencyKey =
          'impcv-${session.analysisId}-${DateTime.now().microsecondsSinceEpoch}-${++_idemSeq}';
    }
    final idemKey = _pendingApplyIdempotencyKey!;

    state = state.copyWith(applying: true, clearError: true);
    try {
      final result = await _repo.applySession(
        analysisId: session.analysisId,
        suggestionKeys: selected,
        confirmedFactKeys: confirmed,
        template: template,
        language: effectiveLanguage,
        idempotencyKey: idemKey,
      );
      if (!ref.mounted || gen != _sessionGen) return null;
      _pendingApplyFingerprint = null;
      _pendingApplyIdempotencyKey = null;
      MobileContentService.invalidateCvRelated();
      ref.invalidate(myCvsProvider);
      ref.invalidate(latestDashboardCvProvider);
      state = state.copyWith(
        applying: false,
        applyResult: result,
      );
      return result;
    } catch (e) {
      if (!ref.mounted || gen != _sessionGen) return null;
      state = state.copyWith(applying: false, error: e);
      return null;
    }
  }
}

final improveCvControllerProvider =
    NotifierProvider.autoDispose<ImproveCvController, ImproveCvState>(
  ImproveCvController.new,
);

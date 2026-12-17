import 'package:flutter/foundation.dart';
import 'package:sirati/shared/models/generated_cv.dart';

/// Upload validation limits matching the `/api/cv-improver/sessions` contract.
class ImproveCvUploadLimits {
  ImproveCvUploadLimits._();

  static const int maxUploadBytes = 5 * 1024 * 1024; // 5 MB
  static const List<String> allowedExtensions = ['pdf', 'docx', 'txt'];
}

enum ImproveCvUploadRejection { tooLarge, unsupportedType, emptyFile }

class ImproveCvUploadRules {
  ImproveCvUploadRules._();

  static ImproveCvUploadRejection? validate({
    required String name,
    required int size,
  }) {
    final trimmed = name.trim().toLowerCase();
    final dot = trimmed.lastIndexOf('.');
    final ext = dot >= 0 && dot < trimmed.length - 1
        ? trimmed.substring(dot + 1)
        : '';
    if (!ImproveCvUploadLimits.allowedExtensions.contains(ext)) {
      return ImproveCvUploadRejection.unsupportedType;
    }
    if (size <= 0) {
      return ImproveCvUploadRejection.emptyFile;
    }
    if (size > ImproveCvUploadLimits.maxUploadBytes) {
      return ImproveCvUploadRejection.tooLarge;
    }
    return null;
  }
}

/// Extracted contact info returned from the uploaded CV.
@immutable
class ImproveCvExtractedContact {
  const ImproveCvExtractedContact({
    this.fullName,
    this.email,
    this.phone,
    this.linkedin,
  });

  final String? fullName;
  final String? email;
  final String? phone;
  final String? linkedin;

  factory ImproveCvExtractedContact.fromJson(dynamic raw) {
    if (raw is! Map) return const ImproveCvExtractedContact();
    return ImproveCvExtractedContact(
      fullName: _trimmedOrNull(raw['full_name']),
      email: _trimmedOrNull(raw['email']),
      phone: _trimmedOrNull(raw['phone']),
      linkedin: _trimmedOrNull(raw['linkedin']),
    );
  }
}

/// One reviewable improvement suggestion returned by the CV Improver API.
@immutable
class ImproveCvSuggestion {
  const ImproveCvSuggestion({
    required this.key,
    required this.section,
    required this.title,
    this.before,
    this.after,
    required this.reason,
    required this.estimatedGain,
    required this.requiresFactConfirmation,
    this.factPrompt,
    required this.locked,
  });

  final String key;
  final String section;
  final String title;
  final String? before;

  /// Null when [locked] is true for free-tier users.
  final String? after;
  final String reason;
  final int estimatedGain;
  final bool requiresFactConfirmation;
  final String? factPrompt;
  final bool locked;

  bool get isUnlocked => !locked;

  /// Whether this suggestion can currently be selected/applied.
  bool canSelect({required bool factConfirmed}) {
    if (locked) return false;
    if (requiresFactConfirmation && !factConfirmed) return false;
    return true;
  }

  factory ImproveCvSuggestion.fromJson(Map<String, dynamic> json) {
    return ImproveCvSuggestion(
      key: json['key']?.toString() ?? '',
      section: json['section']?.toString() ?? 'experience',
      title: json['title']?.toString() ?? '',
      before: _trimmedOrNull(json['before']),
      after: _trimmedOrNull(json['after']),
      reason: json['reason']?.toString() ?? '',
      estimatedGain: _asInt(json['estimated_gain']),
      requiresFactConfirmation: json['requires_fact_confirmation'] == true,
      factPrompt: _trimmedOrNull(json['fact_prompt']),
      locked: json['locked'] == true,
    );
  }
}

/// Active CV improvement audit session returned by
/// `POST /api/cv-improver/sessions` and `GET /api/cv-improver/sessions/{id}`.
@immutable
class ImproveCvSession {
  const ImproveCvSession({
    required this.analysisId,
    required this.cached,
    required this.language,
    required this.targetJobTitle,
    this.originalFilename,
    required this.baselineScore,
    required this.baselineGrade,
    required this.projectedScore,
    required this.scoreDelta,
    required this.isPremium,
    required this.freePreviewLimit,
    required this.unlockedCount,
    required this.lockedCount,
    required this.suggestions,
    required this.extractedContact,
  });

  final int analysisId;
  final bool cached;
  final String language;
  final String targetJobTitle;
  final String? originalFilename;
  final int baselineScore;
  final String baselineGrade;
  final int projectedScore;
  final int scoreDelta;
  final bool isPremium;
  final int freePreviewLimit;
  final int unlockedCount;
  final int lockedCount;
  final List<ImproveCvSuggestion> suggestions;
  final ImproveCvExtractedContact extractedContact;

  List<ImproveCvSuggestion> get unlockedSuggestions =>
      suggestions.where((s) => !s.locked).toList(growable: false);

  List<ImproveCvSuggestion> get lockedSuggestions =>
      suggestions.where((s) => s.locked).toList(growable: false);

  /// Computes live projected score for the currently selected suggestion keys.
  int projectedScoreFor(Set<String> selectedKeys) {
    if (selectedKeys.isEmpty) return baselineScore.clamp(0, 100);
    final selectedGain = suggestions
        .where((s) => !s.locked && selectedKeys.contains(s.key))
        .fold<int>(0, (sum, s) => sum + s.estimatedGain.clamp(0, 100));
    if (selectedGain <= 0) return baselineScore.clamp(0, 100);
    final ceiling = projectedScore.clamp(baselineScore, 100);
    return (baselineScore + selectedGain).clamp(baselineScore, ceiling);
  }

  factory ImproveCvSession.fromJson(Map<String, dynamic> json) {
    final rawSuggestions = json['suggestions'];
    final suggestions = rawSuggestions is List
        ? rawSuggestions
            .whereType<Map>()
            .map((e) =>
                ImproveCvSuggestion.fromJson(Map<String, dynamic>.from(e)))
            .toList(growable: false)
        : const <ImproveCvSuggestion>[];

    final baseline = _asInt(json['baseline_score']).clamp(0, 100);
    final projected =
        _asInt(json['projected_score'], fallback: baseline).clamp(0, 100);
    final delta = _asInt(
      json['score_delta'],
      fallback: (projected - baseline).clamp(0, 100),
    );
    final unlocked = _asInt(
      json['unlocked_count'],
      fallback: suggestions.where((s) => !s.locked).length,
    );
    final locked = _asInt(
      json['locked_count'],
      fallback: suggestions.where((s) => s.locked).length,
    );

    return ImproveCvSession(
      analysisId: _asInt(json['analysis_id']),
      cached: json['cached'] == true,
      language: json['language']?.toString() ?? 'ar',
      targetJobTitle: json['target_job_title']?.toString() ?? '',
      originalFilename: _trimmedOrNull(json['original_filename']),
      baselineScore: baseline,
      baselineGrade: json['baseline_grade']?.toString() ?? '-',
      projectedScore: projected,
      scoreDelta: delta,
      isPremium: json['is_premium'] == true,
      freePreviewLimit: _asInt(json['free_preview_limit'], fallback: 3),
      unlockedCount: unlocked,
      lockedCount: locked,
      suggestions: suggestions,
      extractedContact:
          ImproveCvExtractedContact.fromJson(json['extracted_contact']),
    );
  }
}

/// Result returned by `POST /api/cv-improver/sessions/{analysis}/apply`.
@immutable
class ImproveCvApplyResult {
  const ImproveCvApplyResult({
    required this.generatedCv,
    required this.analysisId,
    required this.appliedSuggestionKeys,
    required this.confirmedFactKeys,
    this.template,
    required this.scoreBefore,
    required this.scoreAfter,
    required this.scoreDelta,
  });

  final GeneratedCv generatedCv;
  final int analysisId;
  final List<String> appliedSuggestionKeys;
  final List<String> confirmedFactKeys;
  final String? template;
  final int scoreBefore;
  final int scoreAfter;
  final int scoreDelta;

  factory ImproveCvApplyResult.fromJson(Map<String, dynamic> json) {
    final cvRaw = json['generated_cv'];
    final cvMap = cvRaw is Map
        ? Map<String, dynamic>.from(cvRaw)
        : const <String, dynamic>{};
    return ImproveCvApplyResult(
      generatedCv: GeneratedCv.fromJson(cvMap),
      analysisId: _asInt(json['analysis_id']),
      appliedSuggestionKeys: _stringList(json['applied_suggestion_keys']),
      confirmedFactKeys: _stringList(json['confirmed_fact_keys']),
      template: _trimmedOrNull(json['template']),
      scoreBefore: _asInt(json['score_before']),
      scoreAfter: _asInt(json['score_after']),
      scoreDelta: _asInt(json['score_delta']),
    );
  }
}

String? _trimmedOrNull(dynamic value) {
  final s = value?.toString().trim();
  return (s == null || s.isEmpty) ? null : s;
}

int _asInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.isFinite ? value.round() : fallback;
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

List<String> _stringList(dynamic raw) {
  if (raw is! List) return const [];
  return raw
      .where((e) => e != null)
      .map((e) => e.toString().trim())
      .where((e) => e.isNotEmpty)
      .toList(growable: false);
}

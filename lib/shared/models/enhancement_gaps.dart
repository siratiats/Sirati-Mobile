/// Response from `GET /cv-analyses/{id}/enhancement-gaps` describing up to 5
/// high-impact factual additions the user can supply before generating an
/// improved CV.
class EnhancementGapsPayload {
  const EnhancementGapsPayload({
    required this.analysisId,
    required this.currentScore,
    required this.estimatedMaxScore,
    required this.skipCeilingScore,
    required this.gaps,
    this.careerPivot,
  });

  final int analysisId;
  final int currentScore;
  final int estimatedMaxScore;
  final int? skipCeilingScore;
  final List<EnhancementGap> gaps;
  final CareerPivotInfo? careerPivot;

  factory EnhancementGapsPayload.fromJson(Map<String, dynamic> json) {
    final rawGaps = json['gaps'];
    final parsedGaps = rawGaps is List
        ? rawGaps
            .whereType<Map>()
            .map(
              (item) => EnhancementGap.fromJson(
                Map<String, dynamic>.from(item),
              ),
            )
            .where((gap) => gap.id.isNotEmpty && gap.type.isNotEmpty)
            .toList()
        : const <EnhancementGap>[];

    final skipCeilingRaw = json['skip_ceiling_score'];
    final skipCeiling =
        skipCeilingRaw == null ? null : _asNullableInt(skipCeilingRaw);

    return EnhancementGapsPayload(
      analysisId: _asInt(json['analysis_id']),
      currentScore: _asInt(json['current_score']),
      estimatedMaxScore: _asInt(json['estimated_max_score']),
      skipCeilingScore: skipCeiling,
      gaps: parsedGaps,
      careerPivot: CareerPivotInfo.fromJson(json['career_pivot']),
    );
  }
}

/// Cross-domain career pivot metadata returned alongside enhancement gaps.
class CareerPivotInfo {
  const CareerPivotInfo({
    required this.isPivot,
    required this.sourceCategory,
    required this.targetCategory,
    required this.sourceLabelAr,
    required this.sourceLabelEn,
    required this.targetLabelAr,
    required this.targetLabelEn,
    this.transferableKeywords = const [],
  });

  final bool isPivot;
  final String sourceCategory;
  final String targetCategory;
  final String sourceLabelAr;
  final String sourceLabelEn;
  final String targetLabelAr;
  final String targetLabelEn;
  final List<String> transferableKeywords;

  String sourceLabelFor({required bool english}) {
    final primary = (english ? sourceLabelEn : sourceLabelAr).trim();
    if (primary.isNotEmpty) return primary;
    return (english ? sourceLabelAr : sourceLabelEn).trim();
  }

  String targetLabelFor({required bool english}) {
    final primary = (english ? targetLabelEn : targetLabelAr).trim();
    if (primary.isNotEmpty) return primary;
    return (english ? targetLabelAr : targetLabelEn).trim();
  }

  static CareerPivotInfo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final rawKeywords = map['transferable_keywords'];
    final keywords = rawKeywords is List
        ? rawKeywords
            .where((item) => item != null)
            .map((item) => item.toString().trim())
            .where((item) => item.isNotEmpty)
            .toList()
        : const <String>[];
    return CareerPivotInfo(
      isPivot: map['is_pivot'] == true,
      sourceCategory: map['source_category']?.toString().trim() ?? '',
      targetCategory: map['target_category']?.toString().trim() ?? '',
      sourceLabelAr: map['source_label_ar']?.toString().trim() ?? '',
      sourceLabelEn: map['source_label_en']?.toString().trim() ?? '',
      targetLabelAr: map['target_label_ar']?.toString().trim() ?? '',
      targetLabelEn: map['target_label_en']?.toString().trim() ?? '',
      transferableKeywords: keywords,
    );
  }
}

/// A single actionable gap returned by the enhancement-gaps endpoint.
class EnhancementGap {
  const EnhancementGap({
    required this.id,
    required this.type,
    required this.titleAr,
    required this.titleEn,
    required this.hintAr,
    required this.hintEn,
    required this.estimatedPoints,
    required this.required,
    this.context,
    this.options = const [],
  });

  static const typeContactLinkedin = 'contact_linkedin';
  static const typeMissingDates = 'missing_dates';
  static const typeMetricBullet = 'metric_bullet';
  static const typeKeywordsConfirm = 'keywords_confirm';
  static const typeCareerPivotConfirm = 'career_pivot_confirm';

  final String id;
  final String type;
  final String titleAr;
  final String titleEn;
  final String hintAr;
  final String hintEn;
  final int estimatedPoints;
  final bool required;
  final String? context;
  final List<String> options;

  String titleFor({required bool english}) {
    final primary = (english ? titleEn : titleAr).trim();
    if (primary.isNotEmpty) return primary;
    return (english ? titleAr : titleEn).trim();
  }

  String hintFor({required bool english}) {
    final primary = (english ? hintEn : hintAr).trim();
    if (primary.isNotEmpty) return primary;
    return (english ? hintAr : hintEn).trim();
  }

  factory EnhancementGap.fromJson(Map<String, dynamic> json) {
    final rawContext = json['context']?.toString().trim();
    final rawOptions = json['options'];
    final parsedOptions = rawOptions is List
        ? rawOptions
            .where((item) => item != null)
            .map((item) => item.toString().trim())
            .where((item) => item.isNotEmpty)
            .toList()
        : const <String>[];

    return EnhancementGap(
      id: json['id']?.toString().trim() ?? '',
      type: json['type']?.toString().trim() ?? '',
      titleAr: json['title_ar']?.toString().trim() ?? '',
      titleEn: json['title_en']?.toString().trim() ?? '',
      hintAr: json['hint_ar']?.toString().trim() ?? '',
      hintEn: json['hint_en']?.toString().trim() ?? '',
      estimatedPoints: _asInt(json['estimated_points']),
      required: json['required'] == true,
      context: (rawContext == null || rawContext.isEmpty) ? null : rawContext,
      options: parsedOptions,
    );
  }
}

/// Result returned when closing `EnhancementGapsSheet`.
///
/// - `null` (sheet dismissed via backdrop/close button) => cancel generation.
/// - `EnhancementGapsDecision.skip()` => proceed without `gap_answers`.
/// - `EnhancementGapsDecision.submit(answers)` => proceed with `gap_answers`.
class EnhancementGapsDecision {
  const EnhancementGapsDecision._({
    required this.skipped,
    this.gapAnswers,
  });

  const EnhancementGapsDecision.skip() : this._(skipped: true);

  const EnhancementGapsDecision.submit(Map<String, dynamic> answers)
      : this._(skipped: false, gapAnswers: answers);

  final bool skipped;
  final Map<String, dynamic>? gapAnswers;
}

int _asInt(Object? value, {int fallback = 0}) {
  return _asNullableInt(value) ?? fallback;
}

int? _asNullableInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.isFinite ? value.round() : null;
  return int.tryParse(value?.toString() ?? '');
}

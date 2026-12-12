import 'package:sirati/shared/models/ai_status.dart';
import 'package:sirati/shared/models/cv_analysis.dart';
import 'package:sirati/shared/models/cv_export_state.dart';

class GeneratedCv {
  final int id;
  final String fullName;
  final String? email;
  final String? phone;
  final String? linkedin;
  final String? location;
  final String targetJobTitle;
  final String? jobDescriptionInput;
  final String language;
  final String? summaryInput;
  final String skillsInput;
  final String experienceInput;
  final String educationInput;
  final String? certificationsInput;
  final bool isFreshGraduate;
  final String? languagesInput;
  final String? projectsInput;
  final String generatedMarkdown;
  final String aiStatus;
  final Map<String, dynamic>? aiOutput;
  final String? aiError;
  final int scoreTotal;
  final bool hasScore;
  final String grade;
  final List<ScoreCriterion> criteria;
  final String? pdfUrl;
  final String? templatePdfUrl;
  final DateTime? createdAt;

  /// Canonical structured CV (`document` in GeneratedCvResource); null when
  /// the server did not send one.
  final Map<String, dynamic>? document;

  /// Server-side export readiness; null when the server did not send it.
  final CvExportState? export;

  /// ATS scorer version used when computing [scoreTotal] (e.g. `'2.2'`).
  final String? scorerVersion;

  /// Originating `CvAnalysis.id` when generated via enhance-from-analysis.
  final int? sourceAnalysisId;

  /// Version-gated before/after ATS score comparison; strictly null unless
  /// the server verified matching `scorer_version` on both records.
  final ScoreComparison? scoreComparison;

  const GeneratedCv({
    required this.id,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.linkedin,
    required this.location,
    required this.targetJobTitle,
    required this.jobDescriptionInput,
    required this.language,
    required this.summaryInput,
    required this.skillsInput,
    required this.experienceInput,
    required this.educationInput,
    required this.certificationsInput,
    this.isFreshGraduate = false,
    this.languagesInput,
    this.projectsInput,
    required this.generatedMarkdown,
    required this.aiStatus,
    required this.aiOutput,
    required this.aiError,
    required this.scoreTotal,
    this.hasScore = true,
    required this.grade,
    required this.criteria,
    required this.pdfUrl,
    required this.templatePdfUrl,
    required this.createdAt,
    this.document,
    this.export,
    this.scorerVersion,
    this.sourceAnalysisId,
    this.scoreComparison,
  });

  factory GeneratedCv.fromJson(Map<String, dynamic> json) {
    return GeneratedCv(
      id: _asInt(json['id']),
      fullName: json['full_name']?.toString() ?? '',
      email: json['email']?.toString(),
      phone: json['phone']?.toString(),
      linkedin: json['linkedin']?.toString(),
      location: json['location']?.toString(),
      targetJobTitle: json['target_job_title']?.toString() ?? '',
      jobDescriptionInput: json['job_description_input']?.toString(),
      language: json['language']?.toString() ?? 'ar',
      summaryInput: json['summary_input']?.toString(),
      skillsInput: json['skills_input']?.toString() ?? '',
      experienceInput: json['experience_input']?.toString() ?? '',
      educationInput: json['education_input']?.toString() ?? '',
      certificationsInput: json['certifications_input']?.toString(),
      isFreshGraduate: json['is_fresh_graduate'] == true,
      languagesInput: json['languages_input']?.toString(),
      projectsInput: json['projects_input']?.toString(),
      generatedMarkdown: json['generated_markdown']?.toString() ?? '',
      aiStatus: json['ai_status']?.toString() ?? AiStatus.notConfigured,
      aiOutput: json['ai_output'] is Map<String, dynamic>
          ? json['ai_output'] as Map<String, dynamic>
          : null,
      aiError: json['ai_error']?.toString(),
      scoreTotal: _asInt(json['score_total']),
      hasScore: switch (num.tryParse(json['score_total']?.toString() ?? '')) {
        final num value when value.isFinite && value >= 0 && value <= 100 =>
          true,
        _ => false,
      },
      grade: json['grade']?.toString() ?? '-',
      criteria: _asList(json['criteria']).map(ScoreCriterion.fromJson).toList(),
      pdfUrl: json['pdf_url']?.toString(),
      templatePdfUrl: json['template_pdf_url']?.toString(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
      document: json['document'] is Map
          ? Map<String, dynamic>.from(json['document'] as Map)
          : null,
      export: CvExportState.fromJson(json['export']),
      scorerVersion: _asNullableTrimmedString(json['scorer_version']),
      sourceAnalysisId: _asNullableInt(json['source_analysis_id']),
      scoreComparison: ScoreComparison.fromJson(json['score_comparison']),
    );
  }

  /// Full resume text for scanning and rewriting. The stored markdown omits the
  /// header (name, target role, contact details) that the exported CV carries,
  /// so a scan of the bare markdown cannot see the candidate's name or contact
  /// info. Blank markdown stays blank so callers keep their fetch fallback.
  String get resumeText {
    if (generatedMarkdown.trim().isEmpty) return '';
    final contact = [email, phone, linkedin, location]
        .whereType<String>()
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .join(' | ');
    final header = [
      if (fullName.trim().isNotEmpty) '# ${fullName.trim()}',
      if (targetJobTitle.trim().isNotEmpty) targetJobTitle.trim(),
      if (contact.isNotEmpty) contact,
    ].join('\n');
    return header.isEmpty ? generatedMarkdown : '$header\n\n$generatedMarkdown';
  }

  /// Facts the AI flagged as missing from the candidate's input (e.g. LinkedIn,
  /// employment dates, quantified metrics) that can raise the ATS score.
  List<String> get missingInformation =>
      _asTrimmedStringList(aiOutput?['missing_information']);

  /// Concise ATS notes generated alongside the CV.
  List<String> get atsNotes => _asTrimmedStringList(aiOutput?['ats_notes']);
}

List<Map<String, dynamic>> _asList(dynamic value) {
  if (value is! List) return const [];
  return value.whereType<Map<String, dynamic>>().toList();
}

List<String> _asTrimmedStringList(dynamic value) {
  if (value is! List) return const [];
  return value
      .where((item) => item != null)
      .map((item) => item.toString().trim())
      .where((item) => item.isNotEmpty)
      .toList();
}

int _asInt(dynamic value, {int fallback = 0}) {
  return _asNullableInt(value) ?? fallback;
}

int? _asNullableInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.isFinite ? value.round() : null;
  return int.tryParse(value?.toString() ?? '');
}

String? _asNullableTrimmedString(dynamic value) {
  final text = value?.toString().trim();
  return (text == null || text.isEmpty) ? null : text;
}

/// Version-gated before/after ATS score comparison returned by the server when
/// a [GeneratedCv] was created from a [CvAnalysis] scored under the same
/// `scorer_version`.
class ScoreComparison {
  const ScoreComparison({
    required this.beforeScore,
    required this.afterScore,
    required this.delta,
    required this.beforeGrade,
    required this.afterGrade,
    required this.scorerVersion,
    required this.criteriaDeltas,
  });

  final int beforeScore;
  final int afterScore;
  final int delta;
  final String beforeGrade;
  final String afterGrade;
  final String scorerVersion;
  final List<CriterionDelta> criteriaDeltas;

  static ScoreComparison? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final beforeScore = _asNullableInt(map['before_score']);
    final afterScore = _asNullableInt(map['after_score']);
    if (beforeScore == null || afterScore == null) return null;
    final delta = _asNullableInt(map['delta']) ?? (afterScore - beforeScore);
    final rawDeltas = map['criteria_deltas'];
    final deltas = rawDeltas is List
        ? rawDeltas
            .whereType<Map>()
            .map(
              (item) => CriterionDelta.fromJson(
                Map<String, dynamic>.from(item),
              ),
            )
            .where((item) => item.label.isNotEmpty)
            .toList()
        : const <CriterionDelta>[];

    return ScoreComparison(
      beforeScore: beforeScore,
      afterScore: afterScore,
      delta: delta,
      beforeGrade: map['before_grade']?.toString().trim() ?? '-',
      afterGrade: map['after_grade']?.toString().trim() ?? '-',
      scorerVersion: map['scorer_version']?.toString().trim() ?? '',
      criteriaDeltas: deltas,
    );
  }
}

/// Per-criterion score change inside [ScoreComparison].
class CriterionDelta {
  const CriterionDelta({
    required this.key,
    required this.label,
    required this.before,
    required this.after,
    required this.delta,
    required this.max,
  });

  final String key;
  final String label;
  final int before;
  final int after;
  final int delta;
  final int max;

  factory CriterionDelta.fromJson(Map<String, dynamic> json) {
    final before = _asInt(json['before']);
    final after = _asInt(json['after']);
    return CriterionDelta(
      key: json['key']?.toString().trim() ?? '',
      label: json['label']?.toString().trim() ?? '',
      before: before,
      after: after,
      delta: _asNullableInt(json['delta']) ?? (after - before),
      max: _asInt(json['max'], fallback: 1),
    );
  }
}

import 'package:sirati/core/storage/preference_store.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/cv_builder/domain/cv_entries.dart' as entries;
import 'package:sirati/shared/models/cv_document.dart' as doc;
import 'package:sirati/shared/models/generated_cv.dart';

/// Immutable snapshot of everything the CV wizard collects.
///
/// Single source for the field list: seeding from an existing CV, the local
/// draft format, and the API payload all go through this type, so adding a
/// field is one change instead of four parallel lists.
class CvFormData {
  const CvFormData({
    this.fullName = '',
    this.email = '',
    this.phone = '',
    this.linkedin = '',
    this.location = '',
    this.languages = '',
    this.isFreshGraduate = false,
    this.targetJobTitle = '',
    this.jobDescription = '',
    this.summary = '',
    this.skills = '',
    this.experience = '',
    this.education = '',
    this.certifications = '',
    this.projectsInput,
    this.language = 'ar',
  });

  /// Minimum experience text accepted by the wizard and the AI enhancer.
  static const minExperienceChars = 80;

  /// Validation caps matching backend `StoreGeneratedCvRequest`.
  static const maxName = 160;
  static const maxPhone = 40;
  static const maxLinkedin = 255;
  static const maxLocation = 160;
  static const maxLanguages = 1000;
  static const maxJobTitle = 160;
  static const maxJobDescription = 4000;
  static const maxSummary = 2000;
  static const maxSkills = 3000;
  static const maxExperience = 12000;
  static const maxEducation = 3000;
  static const maxCertifications = 3000;

  final String fullName;
  final String email;
  final String phone;
  final String linkedin;
  final String location;
  final String languages;
  final bool isFreshGraduate;
  final String targetJobTitle;
  final String jobDescription;
  final String summary;
  final String skills;
  final String experience;
  final String education;
  final String certifications;

  /// Preserved `projects_input` from an existing CV so editing in the wizard
  /// never wipes projects on `PUT`. Null when not present.
  final String? projectsInput;

  /// CV output language: 'ar' or 'en'.
  final String language;

  factory CvFormData.fromGeneratedCv(GeneratedCv cv) {
    final language = _normalizeLanguage(cv.language);
    final rawDoc = cv.document;
    final parsedDoc = rawDoc != null ? doc.CvDocument.fromJson(rawDoc) : null;

    final docFullName = parsedDoc?.personal.fullName.resolve(language).trim() ?? '';
    final docHeadline = parsedDoc?.personal.headline.resolve(language).trim() ?? '';
    final docLocation = parsedDoc?.personal.location.resolve(language).trim() ?? '';
    final docSummary = parsedDoc?.summary.resolve(language).trim() ?? '';

    return CvFormData(
      fullName: cv.fullName.trim().isNotEmpty ? cv.fullName : docFullName,
      email: _firstNonEmpty(cv.email, parsedDoc?.personal.email),
      phone: _firstNonEmpty(cv.phone, parsedDoc?.personal.phone),
      linkedin: _firstNonEmpty(cv.linkedin, parsedDoc?.personal.linkedin),
      location: _firstNonEmpty(cv.location, docLocation),
      languages: _hydrateLanguages(cv.languagesInput, rawDoc, language),
      isFreshGraduate: cv.isFreshGraduate,
      targetJobTitle:
          cv.targetJobTitle.trim().isNotEmpty ? cv.targetJobTitle : docHeadline,
      jobDescription: cv.jobDescriptionInput ?? '',
      summary: _firstNonEmpty(cv.summaryInput, docSummary),
      skills: _hydrateSkills(cv.skillsInput, rawDoc, language),
      experience: _hydrateExperience(cv.experienceInput, rawDoc, language),
      education: _hydrateEducation(cv.educationInput, rawDoc, language),
      certifications:
          _hydrateCertifications(cv.certificationsInput, rawDoc, language),
      projectsInput: _nullable(cv.projectsInput ?? ''),
      language: language,
    );
  }

  /// Reads a locally stored draft. Unknown or missing values fall back to
  /// empty strings so a corrupted draft degrades to an empty form.
  factory CvFormData.fromDraftJson(Map<String, dynamic> json) {
    String read(String key) => json[key]?.toString() ?? '';
    final rawProjects = json['projects_input']?.toString();
    return CvFormData(
      fullName: read('full_name'),
      email: read('email'),
      phone: read('phone'),
      linkedin: read('linkedin'),
      location: read('location'),
      languages: read('languages_input'),
      isFreshGraduate: json['is_fresh_graduate'] == true,
      targetJobTitle: read('target_job_title'),
      jobDescription: read('job_description_input'),
      summary: read('summary_input'),
      skills: read('skills_input'),
      experience: read('experience_input'),
      education: read('education_input'),
      certifications: read('certifications_input'),
      projectsInput: rawProjects != null ? _nullable(rawProjects) : null,
      language: _normalizeLanguage(json['language']),
    );
  }

  /// Wizard step stored with a draft, clamped to `0..stepCount-1`.
  static int stepFromDraftJson(
    Map<String, dynamic> json, {
    required int stepCount,
  }) {
    final raw = json['step'];
    final step = raw is int ? raw : int.tryParse(raw?.toString() ?? '') ?? 0;
    return step.clamp(0, stepCount - 1);
  }

  Map<String, dynamic> toDraftJson({
    required int step,
    required DateTime savedAt,
  }) =>
      {
        'schemaVersion': PreferenceStore.cvDraftSchemaVersion,
        'savedAt': savedAt.toUtc().toIso8601String(),
        'step': step,
        'language': language,
        'full_name': fullName,
        'email': email,
        'phone': phone,
        'linkedin': linkedin,
        'location': location,
        'languages_input': languages,
        'is_fresh_graduate': isFreshGraduate,
        'target_job_title': targetJobTitle,
        'job_description_input': jobDescription,
        'summary_input': summary,
        'skills_input': skills,
        'experience_input': experience,
        'education_input': education,
        'certifications_input': certifications,
        if (projectsInput != null) 'projects_input': projectsInput,
      };

  /// Request body for create/update. Required fields are trimmed; optional
  /// fields become null when blank so the API stores "not provided".
  Map<String, dynamic> toPayload() => {
        'full_name': fullName.trim(),
        'email': _nullable(email),
        'phone': _nullable(phone),
        'linkedin': _nullable(linkedin),
        'location': _nullable(location),
        'languages_input': _nullable(languages),
        'is_fresh_graduate': isFreshGraduate,
        'target_job_title': targetJobTitle.trim(),
        'job_description_input': _nullable(jobDescription),
        'language': language,
        'summary_input': _nullable(summary),
        'skills_input': skills.trim(),
        'experience_input': experience.trim(),
        'education_input': education.trim(),
        'certifications_input': _nullable(certifications),
        if (projectsInput != null && projectsInput!.trim().isNotEmpty)
          'projects_input': projectsInput!.trim(),
      };

  /// True when any text field has non-whitespace content. Language alone
  /// does not make a draft worth keeping.
  bool get hasContent => [
        fullName,
        email,
        phone,
        linkedin,
        location,
        languages,
        targetJobTitle,
        jobDescription,
        summary,
        skills,
        experience,
        education,
        certifications,
        if (projectsInput != null) projectsInput!,
      ].any((v) => v.trim().isNotEmpty);

  /// True when every normalized API payload field matches [other].
  bool samePayloadAs(CvFormData other) {
    final a = toPayload();
    final b = other.toPayload();
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || a[key] != b[key]) return false;
    }
    return true;
  }

  /// True when only identity/contact fields changed relative to [other],
  /// while all AI content fields (language, summary, skills, experience,
  /// education, certifications, languages, job description, graduate flag) stayed identical.
  bool isIdentityOnlyChangeFrom(CvFormData other) {
    final a = toPayload();
    final b = other.toPayload();
    const contentKeys = [
      'language',
      'summary_input',
      'skills_input',
      'experience_input',
      'education_input',
      'certifications_input',
      'languages_input',
      'projects_input',
      'is_fresh_graduate',
      'job_description_input',
    ];
    for (final key in contentKeys) {
      if (a[key] != b[key]) return false;
    }
    const identityKeys = [
      'full_name',
      'email',
      'phone',
      'linkedin',
      'location',
      'target_job_title',
    ];
    return identityKeys.any((key) => a[key] != b[key]);
  }

  static String _firstNonEmpty(String? primary, String? fallback) {
    if (primary != null && primary.trim().isNotEmpty) return primary;
    if (fallback != null && fallback.trim().isNotEmpty) return fallback.trim();
    return primary ?? '';
  }

  static String _hydrateExperience(
    String rawInput,
    Map<String, dynamic>? rawDoc,
    String language,
  ) {
    final list = rawDoc?['experience'];
    if (list is! List || list.isEmpty) return rawInput;
    final docEntries = <entries.ExperienceEntry>[];
    for (final item in list) {
      if (item is! Map) continue;
      final e = doc.ExperienceEntry.fromJson(
        Map<String, dynamic>.from(item),
        defaultLanguage: language,
      );
      final bullets = e.bullets
          .map((b) => b.resolve(language).trim())
          .where((b) => b.isNotEmpty)
          .toList();
      final narrative = e.narrative.resolve(language).trim();
      final joinedBullets = bullets.join('\n');
      final description = bullets.isNotEmpty
          ? (narrative.isNotEmpty && narrative != joinedBullets
              ? '$joinedBullets\n$narrative'
              : joinedBullets)
          : narrative;
      final converted = entries.ExperienceEntry(
        title: e.title.resolve(language).trim(),
        company: e.company.resolve(language).trim(),
        location: e.location.resolve(language).trim(),
        start: e.startDate != null ? entries.parseYearMonth(e.startDate!) : null,
        end: e.isCurrent || e.endDate == null
            ? null
            : entries.parseYearMonth(e.endDate!),
        current: e.isCurrent,
        description: description,
      );
      if (!converted.isBlank) docEntries.add(converted);
    }
    if (docEntries.isEmpty) return rawInput;
    final docHasStructure = docEntries.any((e) =>
        e.title.isNotEmpty ||
        e.company.isNotEmpty ||
        e.location.isNotEmpty ||
        e.start != null);
    if (!docHasStructure) return rawInput;
    if (rawInput.trim().isEmpty) {
      return entries.serializeExperience(docEntries, language);
    }
    final inputEntries = entries.parseExperience(rawInput);
    final inputHasStructure = inputEntries.any(
      (e) => e.title.isNotEmpty || e.company.isNotEmpty || e.start != null,
    );
    final docIsRicher = docEntries.length > inputEntries.length ||
        docEntries.where((e) => e.start != null).length >
            inputEntries.where((e) => e.start != null).length ||
        docEntries.where((e) => e.location.isNotEmpty).length >
            inputEntries.where((e) => e.location.isNotEmpty).length ||
        docEntries.where((e) => e.company.isNotEmpty).length >
            inputEntries.where((e) => e.company.isNotEmpty).length ||
        docEntries.where((e) => e.title.isNotEmpty).length >
            inputEntries.where((e) => e.title.isNotEmpty).length;
    if (!inputHasStructure || docIsRicher) {
      return entries.serializeExperience(docEntries, language);
    }
    return rawInput;
  }

  static String _hydrateEducation(
    String rawInput,
    Map<String, dynamic>? rawDoc,
    String language,
  ) {
    final list = rawDoc?['education'];
    if (list is! List || list.isEmpty) return rawInput;
    final docEntries = <entries.EducationEntry>[];
    for (final item in list) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final deg = doc.LocalizedText.fromJson(
        map['degree'],
        defaultLanguage: language,
      ).resolve(language).trim();
      final field = doc.LocalizedText.fromJson(
        map['field_of_study'] ?? map['field'],
        defaultLanguage: language,
      ).resolve(language).trim();
      final degree = deg.isNotEmpty
          ? (field.isNotEmpty && !deg.contains(field) ? '$deg - $field' : deg)
          : field;
      final institution = doc.LocalizedText.fromJson(
        map['institution'],
        defaultLanguage: language,
      ).resolve(language).trim();
      final startRaw = map['start_date']?.toString();
      final endRaw = (map['graduation_date'] ?? map['end_date'])?.toString();
      final current = map['is_current'] == true;
      final details = doc.LocalizedText.fromJson(
        map['narrative'],
        defaultLanguage: language,
      ).resolve(language).trim();
      final converted = entries.EducationEntry(
        degree: degree,
        institution: institution,
        start: startRaw != null ? entries.parseYearMonth(startRaw) : null,
        end: current || endRaw == null ? null : entries.parseYearMonth(endRaw),
        current: current,
        details: details,
      );
      if (!converted.isBlank) docEntries.add(converted);
    }
    if (docEntries.isEmpty) return rawInput;
    final docHasStructure = docEntries.any((e) =>
        e.degree.isNotEmpty || e.institution.isNotEmpty || e.start != null);
    if (!docHasStructure) return rawInput;
    if (rawInput.trim().isEmpty) {
      return entries.serializeEducation(docEntries, language);
    }
    final inputEntries = entries.parseEducation(rawInput);
    final inputHasStructure = inputEntries.any(
      (e) => e.degree.isNotEmpty || e.institution.isNotEmpty || e.start != null,
    );
    final docIsRicher = docEntries.length > inputEntries.length ||
        docEntries.where((e) => e.start != null).length >
            inputEntries.where((e) => e.start != null).length ||
        docEntries.where((e) => e.end != null).length >
            inputEntries.where((e) => e.end != null).length ||
        docEntries.where((e) => e.institution.isNotEmpty).length >
            inputEntries.where((e) => e.institution.isNotEmpty).length ||
        docEntries.where((e) => e.degree.isNotEmpty).length >
            inputEntries.where((e) => e.degree.isNotEmpty).length;
    if (!inputHasStructure || docIsRicher) {
      return entries.serializeEducation(docEntries, language);
    }
    return rawInput;
  }

  static String _hydrateCertifications(
    String? rawInput,
    Map<String, dynamic>? rawDoc,
    String language,
  ) {
    final fallback = rawInput ?? '';
    final list = rawDoc?['certifications'];
    if (list is! List || list.isEmpty) return fallback;
    final docEntries = <entries.CertificationEntry>[];
    for (final item in list) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final name = doc.LocalizedText.fromJson(
        map['name'],
        defaultLanguage: language,
      ).resolve(language).trim();
      final issuer = doc.LocalizedText.fromJson(
        map['authority'] ?? map['issuer'],
        defaultLanguage: language,
      ).resolve(language).trim();
      final dateRaw = (map['issue_date'] ?? map['date'])?.toString();
      final converted = entries.CertificationEntry(
        name: name,
        issuer: issuer,
        date: dateRaw != null ? entries.parseYearMonth(dateRaw) : null,
      );
      if (!converted.isBlank) docEntries.add(converted);
    }
    if (docEntries.isEmpty) return fallback;
    if (fallback.trim().isEmpty) {
      return entries.serializeCertifications(docEntries);
    }
    final inputEntries = entries.parseCertifications(fallback);
    final docStructuredCount = docEntries
        .where((e) => e.issuer.isNotEmpty || e.date != null)
        .length;
    final inputStructuredCount = inputEntries
        .where((e) => e.issuer.isNotEmpty || e.date != null)
        .length;
    final docIsRicher = docStructuredCount > inputStructuredCount ||
        (docStructuredCount > 0 && !fallback.contains('|'));
    if (docIsRicher) {
      return entries.serializeCertifications(docEntries);
    }
    return fallback;
  }

  static String _hydrateSkills(
    String rawInput,
    Map<String, dynamic>? rawDoc,
    String language,
  ) {
    final list = rawDoc?['skills'];
    if (list is! List || list.isEmpty) return rawInput;
    final docSkills = <String>[];
    for (final item in list) {
      final name = item is Map
          ? doc.Skill.fromJson(
              Map<String, dynamic>.from(item),
              defaultLanguage: language,
            ).name.resolve(language).trim()
          : doc.LocalizedText.fromJson(
              item,
              defaultLanguage: language,
            ).resolve(language).trim();
      if (name.isNotEmpty) docSkills.add(name);
    }
    if (docSkills.isEmpty) return rawInput;
    if (rawInput.trim().isEmpty) return docSkills.join(', ');
    final inputSkills = rawInput
        .split(RegExp(r'[,،\n]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (docSkills.length > inputSkills.length) {
      return docSkills.join(', ');
    }
    return rawInput;
  }

  static String _hydrateLanguages(
    String? rawInput,
    Map<String, dynamic>? rawDoc,
    String language,
  ) {
    final fallback = (rawInput ?? '').trim();
    final list = rawDoc?['languages'];
    if (list is List && list.isNotEmpty) {
      final formatted = <String>[];
      for (final item in list) {
        if (item is Map) {
          final map = Map<String, dynamic>.from(item);
          final name = doc.LocalizedText.fromJson(
            map['name'],
            defaultLanguage: language,
          ).resolve(language).trim();
          final level = doc.LocalizedText.fromJson(
            map['level'] ?? map['proficiency'],
            defaultLanguage: language,
          ).resolve(language).trim();
          if (name.isEmpty) continue;
          formatted.add(level.isEmpty ? name : '$name: $level');
        } else if (item is String && item.trim().isNotEmpty) {
          formatted.add(item.trim());
        }
      }
      if (formatted.isNotEmpty) {
        return formatted.join(' | ');
      }
    }
    return fallback;
  }

  static String? _nullable(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String _normalizeLanguage(Object? value) =>
      AppLocale.contentLanguageOf(value);
}

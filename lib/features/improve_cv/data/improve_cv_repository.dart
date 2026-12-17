import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:sirati/core/network/api_client.dart';
import 'package:sirati/features/improve_cv/domain/improve_cv_session.dart';
import 'package:sirati/shared/services/cv_api_service_provider.dart';

/// Typed access to the `/api/cv-improver/sessions` endpoints.
class ImproveCvRepository {
  const ImproveCvRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<ImproveCvSession> createSession({
    http.MultipartFile? resumeFile,
    String? resumeText,
    int? analysisId,
    String? targetJobTitle,
    String? jobDescription,
    String? language,
  }) async {
    final trimmedTitle = targetJobTitle?.trim() ?? '';
    final trimmedJd = jobDescription?.trim() ?? '';
    final trimmedText = resumeText?.trim() ?? '';

    final Map<String, dynamic> response;
    if (resumeFile != null) {
      response = await _apiClient.postMultipart(
        '/cv-improver/sessions',
        fields: {
          if (trimmedTitle.isNotEmpty) 'target_job_title': trimmedTitle,
          if (trimmedJd.isNotEmpty) 'job_description': trimmedJd,
          if (language != null && language.isNotEmpty) 'language': language,
        },
        file: resumeFile,
      );
    } else {
      response = await _apiClient.postJson(
        '/cv-improver/sessions',
        {
          if (trimmedText.isNotEmpty) 'resume_text': trimmedText,
          if (analysisId != null) 'analysis_id': analysisId,
          if (trimmedTitle.isNotEmpty) 'target_job_title': trimmedTitle,
          if (trimmedJd.isNotEmpty) 'job_description': trimmedJd,
          if (language != null && language.isNotEmpty) 'language': language,
        },
      );
    }

    final data = response['data'];
    return ImproveCvSession.fromJson(
      data is Map ? Map<String, dynamic>.from(data) : const {},
    );
  }

  Future<ImproveCvSession> fetchSession(
    int analysisId, {
    String? language,
  }) async {
    final query = (language == 'ar' || language == 'en')
        ? '?language=$language'
        : '';
    final response =
        await _apiClient.getJson('/cv-improver/sessions/$analysisId$query');
    final data = response['data'];
    return ImproveCvSession.fromJson(
      data is Map ? Map<String, dynamic>.from(data) : const {},
    );
  }

  Future<ImproveCvApplyResult> applySession({
    required int analysisId,
    required List<String> suggestionKeys,
    List<String> confirmedFactKeys = const [],
    String? template,
    String? language,
    String? fullName,
    String? email,
    String? phone,
    String? linkedin,
    String? location,
    String? idempotencyKey,
  }) async {
    final response = await _apiClient.postJson(
      '/cv-improver/sessions/$analysisId/apply',
      {
        'suggestion_keys': suggestionKeys,
        if (confirmedFactKeys.isNotEmpty)
          'confirmed_fact_keys': confirmedFactKeys,
        if (template != null && template.isNotEmpty) 'template': template,
        if (language != null && language.isNotEmpty) 'language': language,
        if (fullName != null && fullName.trim().isNotEmpty)
          'full_name': fullName.trim(),
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        if (linkedin != null && linkedin.trim().isNotEmpty)
          'linkedin': linkedin.trim(),
        if (location != null && location.trim().isNotEmpty)
          'location': location.trim(),
      },
      extraHeaders: idempotencyKey != null && idempotencyKey.isNotEmpty
          ? {'Idempotency-Key': idempotencyKey}
          : null,
    );

    final data = response['data'];
    return ImproveCvApplyResult.fromJson(
      data is Map ? Map<String, dynamic>.from(data) : const {},
    );
  }
}

final improveCvRepositoryProvider = Provider<ImproveCvRepository>(
  (ref) => ImproveCvRepository(ref.watch(cvApiServiceProvider).apiClient),
);

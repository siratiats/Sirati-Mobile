import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:sirati/core/network/api_client.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/storage/auth_token_store.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/shared/models/ai_status.dart';
import 'package:sirati/shared/models/cv_analysis.dart';
import 'package:sirati/shared/models/cv_template.dart';
import 'package:sirati/shared/models/enhancement_gaps.dart';
import 'package:sirati/shared/models/generated_cv.dart';

class CvApiService {
  CvApiService({
    ApiClient? apiClient,
    Future<void> Function(Duration)? pollingDelay,
    Duration Function()? pollingClock,
    // Must stay in sync with App\Services\Ai\AiTimeouts::CLIENT_POLL_SECONDS
    // and remain strictly greater than JOB_SECONDS (180).
    this.pollingTimeout = const Duration(seconds: 210),
  })  : _pollingDelay = pollingDelay ?? Future<void>.delayed,
        _pollingClock = pollingClock,
        _apiClient = apiClient ??
            ApiClient(tokenProvider: const AuthTokenStore().readToken);

  final ApiClient _apiClient;
  final Future<void> Function(Duration) _pollingDelay;
  final Duration Function()? _pollingClock;

  /// The client behind this service, for controllers that stream files.
  ApiClient get apiClient => _apiClient;
  final Duration pollingTimeout;

  Future<CvAnalysis> submitAnalysis({
    required String targetJobTitle,
    required String resumeText,
    String? jobDescription,
    http.MultipartFile? resumeFile,
    String? idempotencyKey,
  }) async {
    final trimmedJd = jobDescription?.trim() ?? '';
    final response = await _apiClient.postMultipart(
      '/cv-analyses',
      fields: {
        'target_job_title': targetJobTitle,
        if (resumeText.trim().isNotEmpty) 'resume_text': resumeText.trim(),
        if (trimmedJd.isNotEmpty) 'job_description': trimmedJd,
      },
      file: resumeFile,
      extraHeaders: {
        ..._idempotencyHeaders(idempotencyKey),
        ...asyncAiHeaders,
      },
    );

    return CvAnalysis.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<CvAnalysis> getAnalysis(int id) async {
    final response = await _apiClient.getJson('/cv-analyses/$id');
    return CvAnalysis.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<AiPollResult<CvAnalysis>> pollAnalysis(
    CvAnalysis initial, {
    bool Function()? isCancelled,
    bool Function()? isPaused,
    void Function(CvAnalysis value)? onProgress,
  }) {
    return _poll<CvAnalysis>(
      initial: initial,
      statusOf: (value) => value.aiStatus,
      refresh: () => getAnalysis(initial.id),
      isCancelled: isCancelled,
      isPaused: isPaused,
      onProgress: onProgress,
    );
  }

  Future<List<CvAnalysis>> listAnalyses() async {
    final page = await listAnalysesPage();
    return page.items;
  }

  Future<PagedList<CvAnalysis>> listAnalysesPage({int page = 1}) async {
    final response =
        await _apiClient.getJson('/cv-analyses?page=$page&per_page=20');
    return PagedList(
      items: (response['data'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(CvAnalysis.fromJson)
          .toList(),
      currentPage: _intMeta(response, 'current_page', page),
      lastPage: _intMeta(response, 'last_page', 1),
    );
  }

  /// Creates a CV and returns immediately with `ai_status: queued`.
  ///
  /// `X-Sirati-Async` is what makes the server queue the OpenAI call instead of
  /// running it inside the request. Without it the POST blocks for the whole
  /// generation (15-30s, longer in Arabic, up to ~75s if the provider fallback
  /// kicks in) while holding a PHP worker. Callers must follow this with
  /// [pollGeneratedCv].
  Future<GeneratedCv> generateCv(
    Map<String, dynamic> payload, {
    String? idempotencyKey,
  }) async {
    final response = await _apiClient.postJson(
      '/generated-cvs',
      payload,
      extraHeaders: {
        ..._idempotencyHeaders(idempotencyKey),
        ...asyncAiHeaders,
      },
    );
    return GeneratedCv.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> enhanceCvField({
    required String field,
    required String draft,
    required String jobTitle,
    required String language,
    String? context,
  }) async {
    final response = await _apiClient.postJson(
      '/generated-cvs/enhance-field',
      {
        'field': field,
        'draft': draft,
        'job_title': jobTitle,
        'language': language,
        if (context != null && context.trim().isNotEmpty)
          'context': context.trim(),
      },
    );

    final data = response['data'];
    if (data is! Map<String, dynamic>) return const {};

    return {
      'enhanced_text': data['enhanced_text']?.toString() ?? '',
      'changes_made': _stringList(data['changes_made']),
      'missing_facts': _stringList(data['missing_facts']),
      'ats_keywords_added': _stringList(data['ats_keywords_added']),
      'unverified_claims': _unverifiedClaims(data['unverified_claims']),
      if (data['ai_status'] != null)
        'ai_status': data['ai_status'].toString(),
      if (data['ai_error'] != null) 'ai_error': data['ai_error'].toString(),
    };
  }

  Future<Map<String, dynamic>> enhanceJobDescription({
    required String targetJobTitle,
    required String jobDescription,
    required String language,
  }) async {
    final response = await _apiClient.postJson(
      '/generated-cvs/enhance-job-description',
      {
        'target_job_title': targetJobTitle,
        'job_description': jobDescription,
        'language': language,
      },
    );

    final data = response['data'];
    return data is Map<String, dynamic> ? data : const {};
  }

  List<String> _stringList(dynamic value) => value is List
      ? value
          .map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty)
          .toList()
      : const [];

  List<Map<String, String>> _unverifiedClaims(dynamic value) {
    if (value is! List) return const [];

    return value
        .whereType<Map>()
        .map((claim) => {
              'text': claim['text']?.toString().trim() ?? '',
              'kind': claim['kind']?.toString() ?? '',
            })
        .where((claim) =>
            claim['text']!.isNotEmpty &&
            (claim['kind'] == 'date' ||
                claim['kind'] == 'employer' ||
                claim['kind'] == 'metric'))
        .toList();
  }

  Future<GeneratedCv> updateGeneratedCv(
    int id,
    Map<String, dynamic> payload,
  ) async {
    final response = await _apiClient.putJson(
      '/generated-cvs/$id',
      payload,
      extraHeaders: asyncAiHeaders,
    );
    return GeneratedCv.fromJson(response['data'] as Map<String, dynamic>);
  }

  /// Requests server-side cancellation for a pending CV generation and
  /// returns the updated CV alongside whether quota was refunded.
  Future<({GeneratedCv cv, bool refunded})> cancelGeneratedCv(int id) async {
    final response = await _apiClient.postJson(
      '/generated-cvs/$id/cancel',
      const <String, dynamic>{},
    );
    return (
      cv: GeneratedCv.fromJson(_dataMap(response)),
      refunded: response['refunded'] == true,
    );
  }

  /// Retries AI generation on an existing CV without creating a duplicate.
  Future<GeneratedCv> retryGeneratedCv(int id) async {
    final response = await _apiClient.postJson(
      '/generated-cvs/$id/retry',
      const <String, dynamic>{},
      extraHeaders: asyncAiHeaders,
    );
    return GeneratedCv.fromJson(_dataMap(response));
  }

  Future<void> deleteGeneratedCv(int id) async {
    await _apiClient.deleteJson('/generated-cvs/$id');
  }

  Future<EnhancementGapsPayload> fetchEnhancementGaps(int analysisId) async {
    final response = await _apiClient.getJson(
      '/cv-analyses/$analysisId/enhancement-gaps',
    );
    return EnhancementGapsPayload.fromJson(
      response['data'] as Map<String, dynamic>,
    );
  }

  Future<GeneratedCv> generateCvFromAnalysis({
    required int analysisId,
    required Map<String, dynamic> overrides,
    Map<String, dynamic>? gapAnswers,
    String? idempotencyKey,
  }) async {
    final body = <String, dynamic>{
      ...overrides,
      if (gapAnswers != null && gapAnswers.isNotEmpty)
        'gap_answers': gapAnswers,
    };
    final response = await _apiClient.postJson(
      '/cv-analyses/$analysisId/generated-cv',
      body,
      extraHeaders: {
        ..._idempotencyHeaders(idempotencyKey),
        ...asyncAiHeaders,
      },
    );

    return GeneratedCv.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<GeneratedCv> getGeneratedCv(int id) async {
    final response = await _apiClient.getJson('/generated-cvs/$id');
    return GeneratedCv.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<AiPollResult<GeneratedCv>> pollGeneratedCv(
    GeneratedCv initial, {
    bool Function()? isCancelled,
    bool Function()? isPaused,
    void Function(GeneratedCv value)? onProgress,
  }) {
    return _poll<GeneratedCv>(
      initial: initial,
      statusOf: (value) => value.aiStatus,
      refresh: () => getGeneratedCv(initial.id),
      isCancelled: isCancelled,
      isPaused: isPaused,
      onProgress: onProgress,
    );
  }

  Future<List<GeneratedCv>> listGeneratedCvs() async {
    final page = await listGeneratedCvsPage();
    return page.items;
  }

  Future<PagedList<GeneratedCv>> listGeneratedCvsPage({int page = 1}) async {
    final response =
        await _apiClient.getJson('/generated-cvs?page=$page&per_page=20');
    return PagedList(
      items: (response['data'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(GeneratedCv.fromJson)
          .toList(),
      currentPage: _intMeta(response, 'current_page', page),
      lastPage: _intMeta(response, 'last_page', 1),
    );
  }

  /// Starts a Job Match for a saved CV. The deterministic score is in the
  /// response; AI advice is always queued (`ai_status`). Returns the raw
  /// `JobMatchResource` map — the job_match feature owns the typed model.
  ///
  /// The field is `job_description_input` (not `job_description`). Reusing
  /// [idempotencyKey] replays the same match instead of spending quota.
  Future<Map<String, dynamic>> createJobMatch({
    required int generatedCvId,
    required String jobDescription,
    String? targetJobTitle,
    String? language,
    String? idempotencyKey,
  }) async {
    final title = targetJobTitle?.trim() ?? '';
    final response = await _apiClient.postJson(
      '/job-matches',
      {
        'generated_cv_id': generatedCvId,
        'job_description_input': jobDescription.trim(),
        if (title.isNotEmpty) 'target_job_title': title,
        if (language == 'ar' || language == 'en') 'language': language,
      },
      extraHeaders: _idempotencyHeaders(idempotencyKey),
    );
    return _dataMap(response);
  }

  /// One refresh of a Job Match. This route shares the `ai-heavy` throttle
  /// with create, so callers must poll sparingly.
  Future<Map<String, dynamic>> getJobMatch(int id) async {
    final response = await _apiClient.getJson('/job-matches/$id');
    return _dataMap(response);
  }

  /// Requeues failed advice without creating a match or spending quota.
  Future<Map<String, dynamic>> retryJobMatchAdvice(int id) async {
    final response = await _apiClient.postJson(
      '/job-matches/$id/retry-advice',
      const <String, dynamic>{},
    );
    return _dataMap(response);
  }

  /// Applies the selected suggestions to a NEW CV copy (the source CV is not
  /// modified) and returns it with the updated raw job match.
  Future<({GeneratedCv generatedCv, Map<String, dynamic> jobMatch})>
      applyJobMatchSuggestions(
    int id,
    List<String> suggestionKeys, {
    List<String> confirmedFactKeys = const [],
  }) async {
    final response = await _apiClient.postJson(
      '/job-matches/$id/apply-suggestions',
      {
        'suggestion_keys': suggestionKeys,
        'confirmed_fact_keys': confirmedFactKeys,
      },
    );
    final data = _dataMap(response);
    final cv = data['generated_cv'];
    final match = data['job_match'];
    if (cv is! Map<String, dynamic> || match is! Map<String, dynamic>) {
      throw const FormatException('Malformed apply-suggestions response.');
    }
    return (generatedCv: GeneratedCv.fromJson(cv), jobMatch: match);
  }

  Map<String, dynamic> _dataMap(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is Map<String, dynamic>) return data;
    throw const FormatException('Response has no data object.');
  }

  /// Opt-in header that makes the API queue AI work and return immediately.
  static const Map<String, String> asyncAiHeaders = {'X-Sirati-Async': '1'};

  Map<String, String> _idempotencyHeaders(String? key) {
    if (key == null || key.isEmpty) return const {};
    return {'Idempotency-Key': key};
  }

  int _intMeta(Map<String, dynamic> response, String key, int fallback) {
    final meta = response['meta'];
    if (meta is! Map) return fallback;
    final value = meta[key];
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  /// PDF designs for a CV written in [language] (the CV's own language,
  /// not the app's).
  Future<List<CvTemplate>> listCvTemplates({required String language}) async {
    final response = await _apiClient.getJson(
      '/mobile/cv-templates?lang=${AppLocale.contentLanguageOf(language)}',
    );
    final data = response['data'];
    final items = data is Map<String, dynamic> ? data['items'] : null;

    return (items as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(CvTemplate.fromJson)
        .where((template) => template.slug.isNotEmpty)
        .toList();
  }

  String pdfUrlForTemplate(GeneratedCv cv, String? templateSlug) {
    final baseUrl = (cv.templatePdfUrl?.isNotEmpty ?? false)
        ? cv.templatePdfUrl!
        : (cv.pdfUrl ?? '');
    if (baseUrl.isEmpty) return '';

    final uri = Uri.parse(baseUrl);
    if (templateSlug == null || templateSlug.isEmpty) {
      return uri.toString();
    }

    return uri.replace(queryParameters: {
      ...uri.queryParameters,
      'template': templateSlug,
    }).toString();
  }

  /// Deterministic adaptive poll cadence for [pollAnalysis] and
  /// [pollGeneratedCv].
  ///
  /// Both `GET /cv-analyses/{id}` and `GET /generated-cvs/{id}` sit outside
  /// `throttle:ai-heavy` (which guards POST creation and Job Match routes):
  /// - `< 1500ms`: `800ms` so cached or fast completions resolve in `< 1s`.
  /// - `1500ms .. < 20s`: `1200ms` during the active AI completion window.
  /// - `20s .. < 35s`: `2500ms` mid-tail backoff.
  /// - `>= 35s`: `5000ms` long-tail backoff up to [pollingTimeout].
  static Duration pollDelayForElapsed(Duration elapsed) {
    if (elapsed < const Duration(milliseconds: 1500)) {
      return const Duration(milliseconds: 800);
    }
    if (elapsed < const Duration(seconds: 20)) {
      return const Duration(milliseconds: 1200);
    }
    if (elapsed < const Duration(seconds: 35)) {
      return const Duration(milliseconds: 2500);
    }
    return const Duration(seconds: 5);
  }

  /// Polls until [statusOf] leaves the pending states.
  ///
  /// [onProgress] fires on every refreshed value so the caller can surface real
  /// job state (queued vs processing) instead of a timer-driven guess.
  Future<AiPollResult<T>> _poll<T>({
    required T initial,
    required String Function(T value) statusOf,
    required Future<T> Function() refresh,
    bool Function()? isCancelled,
    bool Function()? isPaused,
    void Function(T value)? onProgress,
  }) async {
    var current = initial;
    var wasPaused = false;
    var consecutiveTransientErrors = 0;
    final stopwatch = Stopwatch()..start();
    final startedAt = _pollingClock?.call();
    Duration elapsed() =>
        startedAt != null ? _pollingClock!() - startedAt : stopwatch.elapsed;

    while (AiStatus.isPending(statusOf(current))) {
      if (isCancelled?.call() ?? false) {
        return AiPollResult(value: current, cancelled: true);
      }

      final pausedNow = isPaused?.call() ?? false;
      final nowElapsed = elapsed();
      if (nowElapsed >= pollingTimeout) {
        if (wasPaused && !pausedNow) {
          // Resumed from a background pause after the timeout window elapsed:
          // attempt one final refresh in case the server already finished.
          try {
            current = await refresh().timeout(const Duration(seconds: 10));
          } on TimeoutException {
            if (isCancelled?.call() ?? false) {
              return AiPollResult(value: current, cancelled: true);
            }
            return AiPollResult(value: current, timedOut: true);
          }
          if (isCancelled?.call() ?? false) {
            return AiPollResult(value: current, cancelled: true);
          }
          onProgress?.call(current);
          if (!AiStatus.isPending(statusOf(current))) {
            return AiPollResult(value: current);
          }
        }
        return AiPollResult(value: current, timedOut: true);
      }

      if (pausedNow) {
        wasPaused = true;
        const pauseDelay = Duration(milliseconds: 250);
        final remaining = pollingTimeout - nowElapsed;
        await _pollingDelay(pauseDelay < remaining ? pauseDelay : remaining);
        continue;
      }

      wasPaused = false;

      final delay = pollDelayForElapsed(nowElapsed);
      final remaining = pollingTimeout - nowElapsed;
      await _pollingDelay(delay < remaining ? delay : remaining);

      if (isCancelled?.call() ?? false) {
        return AiPollResult(value: current, cancelled: true);
      }
      if (isPaused?.call() ?? false) {
        wasPaused = true;
        continue;
      }
      final afterSleepElapsed = elapsed();
      if (afterSleepElapsed >= pollingTimeout) {
        return AiPollResult(value: current, timedOut: true);
      }

      try {
        current =
            await refresh().timeout(pollingTimeout - afterSleepElapsed);
        consecutiveTransientErrors = 0;
      } on TimeoutException {
        if (isCancelled?.call() ?? false) {
          return AiPollResult(value: current, cancelled: true);
        }
        return AiPollResult(value: current, timedOut: true);
      } on ApiException catch (error) {
        if (isCancelled?.call() ?? false) {
          return AiPollResult(value: current, cancelled: true);
        }
        if (!error.isRetryable || ++consecutiveTransientErrors >= 3) {
          rethrow;
        }
        continue;
      }
      if (isCancelled?.call() ?? false) {
        return AiPollResult(value: current, cancelled: true);
      }
      onProgress?.call(current);
    }

    return AiPollResult(value: current);
  }
}

class PagedList<T> {
  final List<T> items;
  final int currentPage;
  final int lastPage;

  const PagedList({
    required this.items,
    required this.currentPage,
    required this.lastPage,
  });

  bool get hasMore => currentPage < lastPage;
}

class AiPollResult<T> {
  final T value;
  final bool timedOut;
  final bool cancelled;

  const AiPollResult({
    required this.value,
    this.timedOut = false,
    this.cancelled = false,
  });
}

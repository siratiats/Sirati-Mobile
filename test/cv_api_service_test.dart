import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sirati/core/network/api_client.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/storage/auth_token_store.dart';
import 'package:sirati/shared/models/ai_status.dart';
import 'package:sirati/shared/models/cv_analysis.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/services/auth_api_service.dart';
import 'package:sirati/shared/services/cv_api_service.dart';

void main() {
  group('CvApiService', () {
    test('lists CV analyses from Laravel resource collection JSON', () async {
      final service = CvApiService(
        apiClient: ApiClient(
          httpClient: MockClient((request) async {
            expect(request.method, 'GET');
            expect(request.url.path, '/api/cv-analyses');
            expect(request.headers['x-sirati-async'], '1');

            return _jsonResponse({
              'data': [
                _analysisJson(id: 7, targetJobTitle: 'Laravel Developer'),
              ],
            });
          }),
        ),
      );

      final analyses = await service.listAnalyses();

      expect(analyses, hasLength(1));
      expect(analyses.single.id, 7);
      expect(analyses.single.targetJobTitle, 'Laravel Developer');
      expect(analyses.single.criteria.single.label, 'Keywords');
    });

    test('submits analysis as multipart request', () async {
      final service = CvApiService(
        apiClient: ApiClient(
          httpClient: MockClient((request) async {
            expect(request.method, 'POST');
            expect(request.url.path, '/api/cv-analyses');
            expect(request.headers['content-type'],
                contains('multipart/form-data'));
            expect(request.headers['x-sirati-async'], '1');

            final body = request.body;
            expect(body, contains('name="target_job_title"'));
            expect(body, contains('Data Analyst'));
            expect(body, contains('name="resume_text"'));
            expect(body, contains('Resume text'));

            return _jsonResponse(
                {'data': _analysisJson(targetJobTitle: 'Data Analyst')},
                statusCode: 201);
          }),
        ),
      );

      final analysis = await service.submitAnalysis(
        targetJobTitle: 'Data Analyst',
        resumeText: '  Resume text  ',
      );

      expect(analysis.targetJobTitle, 'Data Analyst');
      expect(analysis.scoreTotal, 82);
    });

    test('generates CV from JSON payload', () async {
      final service = CvApiService(
        apiClient: ApiClient(
          httpClient: MockClient((request) async {
            expect(request.method, 'POST');
            expect(request.url.path, '/api/generated-cvs');
            expect(request.headers['x-sirati-async'], '1');
            expect(
                request.headers['content-type'], contains('application/json'));

            final payload = jsonDecode(request.body) as Map<String, dynamic>;
            expect(payload['full_name'], 'Salem Sayer');
            expect(payload['language'], 'en');

            return _jsonResponse({'data': _generatedCvJson()}, statusCode: 201);
          }),
        ),
      );

      final generatedCv = await service.generateCv({
        'full_name': 'Salem Sayer',
        'target_job_title': 'Backend Developer',
        'language': 'en',
        'skills_input': 'PHP, Laravel, APIs',
        'experience_input':
            'Built backend APIs for internal teams with measurable outcomes.',
        'education_input': 'BSc Computer Science',
      });

      expect(generatedCv.id, 9);
      expect(generatedCv.fullName, 'Salem Sayer');
      expect(
          generatedCv.pdfUrl, 'http://localhost:8000/api/generated-cvs/9/pdf');
    });

    test('throws displayable Laravel validation errors', () async {
      final service = CvApiService(
        apiClient: ApiClient(
          httpClient: MockClient((request) async {
            return _jsonResponse({
              'message': 'The resume text field is required.',
              'errors': {
                'resume_text': ['Paste resume text or upload a file.'],
              },
            }, statusCode: 422);
          }),
        ),
      );

      expect(
        () => service.submitAnalysis(
            targetJobTitle: 'Backend Developer', resumeText: ''),
        throwsA(
          isA<ApiException>().having(
            (exception) => exception.displayMessage,
            'displayMessage',
            'Paste resume text or upload a file.',
          ),
        ),
      );
    });

    test('pollDelayForElapsed enforces exact window boundaries', () {
      const cases = <(Duration, Duration)>[
        (Duration.zero, Duration(milliseconds: 800)),
        (Duration(milliseconds: 799), Duration(milliseconds: 800)),
        (Duration(milliseconds: 800), Duration(milliseconds: 800)),
        (Duration(milliseconds: 1499), Duration(milliseconds: 800)),
        (Duration(milliseconds: 1500), Duration(milliseconds: 1200)),
        (Duration(seconds: 10), Duration(milliseconds: 1200)),
        (Duration(milliseconds: 19999), Duration(milliseconds: 1200)),
        (Duration(seconds: 20), Duration(milliseconds: 2500)),
        (Duration(seconds: 28), Duration(milliseconds: 2500)),
        (Duration(milliseconds: 34999), Duration(milliseconds: 2500)),
        (Duration(seconds: 35), Duration(seconds: 5)),
        (Duration(seconds: 120), Duration(seconds: 5)),
      ];

      for (final (elapsed, expected) in cases) {
        expect(
          CvApiService.pollDelayForElapsed(elapsed),
          expected,
          reason: 'elapsed=$elapsed',
        );
      }

      // Monotonic non-decreasing invariant across arbitrary elapsed values.
      var previous = Duration.zero;
      for (var ms = 0; ms <= 60000; ms += 250) {
        final delay =
            CvApiService.pollDelayForElapsed(Duration(milliseconds: ms));
        expect(delay >= previous, isTrue,
            reason: 'schedule must be monotonic at ${ms}ms');
        previous = delay;
      }
    });

    test('fast initial 800ms poll catches cached or immediate CV completion',
        () async {
      var now = Duration.zero;
      var refreshes = 0;
      final delays = <Duration>[];
      final progressStatuses = <String>[];
      final service = CvApiService(
        pollingClock: () => now,
        pollingDelay: (delay) async {
          delays.add(delay);
          now += delay;
        },
        apiClient: ApiClient(
          httpClient: MockClient((request) async {
            expect(request.method, 'GET');
            expect(request.url.path, '/api/generated-cvs/9');
            refreshes++;
            now += const Duration(milliseconds: 50);
            return _jsonResponse({
              'data': {
                ..._generatedCvJson(),
                'ai_status': AiStatus.completed,
              },
            });
          }),
        ),
      );
      final initial = GeneratedCv.fromJson({
        ..._generatedCvJson(),
        'ai_status': AiStatus.queued,
      });

      final result = await service.pollGeneratedCv(
        initial,
        onProgress: (cv) => progressStatuses.add(cv.aiStatus),
      );

      expect(result.value.aiStatus, AiStatus.completed);
      expect(result.timedOut, isFalse);
      expect(result.cancelled, isFalse);
      expect(refreshes, 1);
      expect(delays, const [Duration(milliseconds: 800)]);
      expect(now < const Duration(seconds: 1), isTrue);
      expect(progressStatuses, [AiStatus.completed]);
    });

    test('already-terminal initial state returns immediately without polling',
        () async {
      for (final terminal in [
        AiStatus.completed,
        AiStatus.failed,
        AiStatus.notConfigured,
      ]) {
        var delays = 0;
        var refreshes = 0;
        final service = CvApiService(
          pollingDelay: (_) async => delays++,
          apiClient: ApiClient(
            httpClient: MockClient((_) async {
              refreshes++;
              return _jsonResponse({'data': _generatedCvJson()});
            }),
          ),
        );
        final initial = GeneratedCv.fromJson({
          ..._generatedCvJson(),
          'ai_status': terminal,
        });

        final result = await service.pollGeneratedCv(initial);
        expect(result.value.aiStatus, terminal);
        expect(delays, 0, reason: 'terminal=$terminal must not sleep');
        expect(refreshes, 0, reason: 'terminal=$terminal must not GET');
      }
    });

    test(
        'walks adaptive polling windows (800ms -> 1200ms -> 2500ms -> 5000ms) '
        'until completion', () async {
      var now = Duration.zero;
      var refreshes = 0;
      final delays = <Duration>[];
      final sampledWindows = <(Duration, Duration)>[];
      final service = CvApiService(
        pollingClock: () => now,
        pollingDelay: (delay) async {
          sampledWindows.add((now, delay));
          delays.add(delay);
          now += delay;
        },
        apiClient: ApiClient(
          httpClient: MockClient((request) async {
            refreshes++;
            // Complete once we have exercised the >=35s (5000ms) tail window.
            final status = now >= const Duration(seconds: 40)
                ? AiStatus.completed
                : AiStatus.processing;
            return _jsonResponse({
              'data': {
                ..._analysisJson(),
                'ai_status': status,
              },
            });
          }),
        ),
      );
      final initial = CvAnalysis.fromJson({
        ..._analysisJson(),
        'ai_status': AiStatus.queued,
      });

      final result = await service.pollAnalysis(initial);

      expect(result.value.aiStatus, AiStatus.completed);
      expect(result.timedOut, isFalse);
      expect(refreshes, delays.length);
      expect(delays.toSet(), {
        const Duration(milliseconds: 800),
        const Duration(milliseconds: 1200),
        const Duration(milliseconds: 2500),
        const Duration(seconds: 5),
      });
      for (final (elapsedAtDecision, chosenDelay) in sampledWindows) {
        expect(
          chosenDelay,
          CvApiService.pollDelayForElapsed(elapsedAtDecision),
          reason: 'at elapsed=$elapsedAtDecision',
        );
      }
    });

    test('clamps final poll sleep to remaining timeout budget and expires',
        () async {
      var now = Duration.zero;
      var refreshes = 0;
      final delays = <Duration>[];
      final service = CvApiService(
        pollingTimeout: const Duration(milliseconds: 37000),
        pollingClock: () => now,
        pollingDelay: (delay) async {
          delays.add(delay);
          now += delay;
        },
        apiClient: ApiClient(
          httpClient: MockClient((_) async {
            refreshes++;
            return _jsonResponse({
              'data': {
                ..._generatedCvJson(),
                'ai_status': AiStatus.processing,
              },
            });
          }),
        ),
      );
      final initial = GeneratedCv.fromJson({
        ..._generatedCvJson(),
        'ai_status': AiStatus.queued,
      });

      final result = await service.pollGeneratedCv(initial);

      expect(result.timedOut, isTrue);
      expect(result.cancelled, isFalse);
      expect(now, const Duration(milliseconds: 37000));
      // At >=35s the 5000ms tail delay must clamp to the remaining <=2000ms,
      // and post-sleep timeout check must exit without an extra GET.
      expect(delays.last < const Duration(seconds: 5), isTrue);
      expect(refreshes, delays.length - 1);
    });

    test('cancellation stops before or during sleep without issuing HTTP GET',
        () async {
      // 1) Pre-sleep cancellation: zero sleeps, zero GETs.
      var preSleeps = 0;
      var preRefreshes = 0;
      final preService = CvApiService(
        pollingDelay: (_) async => preSleeps++,
        apiClient: ApiClient(
          httpClient: MockClient((_) async {
            preRefreshes++;
            return _jsonResponse({'data': _analysisJson()});
          }),
        ),
      );
      final initial = CvAnalysis.fromJson({
        ..._analysisJson(),
        'ai_status': AiStatus.queued,
      });
      final preResult = await preService.pollAnalysis(
        initial,
        isCancelled: () => true,
      );
      expect(preResult.cancelled, isTrue);
      expect(preResult.timedOut, isFalse);
      expect(preSleeps, 0);
      expect(preRefreshes, 0);

      // 2) Mid-sleep cancellation: exits right after delay, zero GETs.
      var cancelled = false;
      var midRefreshes = 0;
      final midDelays = <Duration>[];
      final midService = CvApiService(
        pollingDelay: (delay) async {
          midDelays.add(delay);
          cancelled = true;
        },
        apiClient: ApiClient(
          httpClient: MockClient((_) async {
            midRefreshes++;
            return _jsonResponse({'data': _analysisJson()});
          }),
        ),
      );
      final midResult = await midService.pollAnalysis(
        initial,
        isCancelled: () => cancelled,
      );
      expect(midResult.cancelled, isTrue);
      expect(midDelays, const [Duration(milliseconds: 800)]);
      expect(midRefreshes, 0);
    });

    test('pause sleeps in 250ms ticks without GETs and resumes cleanly',
        () async {
      var now = Duration.zero;
      var paused = true;
      var refreshes = 0;
      final delays = <Duration>[];
      final service = CvApiService(
        pollingClock: () => now,
        pollingDelay: (delay) async {
          delays.add(delay);
          now += delay;
          if (now >= const Duration(milliseconds: 750)) {
            paused = false;
          }
        },
        apiClient: ApiClient(
          httpClient: MockClient((_) async {
            refreshes++;
            return _jsonResponse({
              'data': {
                ..._analysisJson(),
                'ai_status': AiStatus.completed,
              },
            });
          }),
        ),
      );
      final initial = CvAnalysis.fromJson({
        ..._analysisJson(),
        'ai_status': AiStatus.queued,
      });

      final result = await service.pollAnalysis(
        initial,
        isPaused: () => paused,
      );

      expect(result.value.aiStatus, AiStatus.completed);
      expect(refreshes, 1);
      // 3 pause ticks of 250ms (=750ms < 1500ms), then one 800ms poll tick.
      expect(delays, const [
        Duration(milliseconds: 250),
        Duration(milliseconds: 250),
        Duration(milliseconds: 250),
        Duration(milliseconds: 800),
      ]);
    });

    test('polling timeout includes time spent receiving an HTTP response',
        () async {
      var refreshes = 0;
      final service = CvApiService(
        pollingTimeout: const Duration(milliseconds: 80),
        pollingDelay: (_) async {},
        apiClient: ApiClient(
          httpClient: MockClient((request) async {
            refreshes++;
            await Future<void>.delayed(const Duration(milliseconds: 150));
            return _jsonResponse({
              'data': {
                ..._analysisJson(),
                'ai_status': AiStatus.processing,
              },
            });
          }),
        ),
      );
      final initial = CvAnalysis.fromJson({
        ..._analysisJson(),
        'ai_status': AiStatus.queued,
      });

      final result = await service.pollAnalysis(initial);

      expect(result.timedOut, isTrue);
      expect(result.value.scoreTotal, 82);
      expect(refreshes, 1);
    });

    test('paused polling still expires without issuing HTTP requests',
        () async {
      var refreshes = 0;
      final service = CvApiService(
        pollingTimeout: const Duration(milliseconds: 40),
        pollingDelay: (_) =>
            Future<void>.delayed(const Duration(milliseconds: 25)),
        apiClient: ApiClient(httpClient: MockClient((_) async {
          refreshes++;
          return _jsonResponse({'data': _analysisJson()});
        })),
      );
      final initial = CvAnalysis.fromJson({
        ..._analysisJson(),
        'ai_status': AiStatus.queued,
      });
      final result = await service.pollAnalysis(initial, isPaused: () => true);
      expect(result.timedOut, isTrue);
      expect(refreshes, 0);
    });

    test(
        'cancellation during in-flight refresh returns cancelled and never invokes onProgress',
        () async {
      var cancelled = false;
      var refreshes = 0;
      final progressEvents = <String>[];
      final service = CvApiService(
        pollingDelay: (_) async {},
        apiClient: ApiClient(
          httpClient: MockClient((_) async {
            refreshes++;
            // Caller disposes while HTTP request is in flight.
            cancelled = true;
            return _jsonResponse({
              'data': {
                ..._generatedCvJson(),
                'ai_status': AiStatus.completed,
              },
            });
          }),
        ),
      );
      final initial = GeneratedCv.fromJson({
        ..._generatedCvJson(),
        'ai_status': AiStatus.queued,
      });

      final result = await service.pollGeneratedCv(
        initial,
        isCancelled: () => cancelled,
        onProgress: (cv) => progressEvents.add(cv.aiStatus),
      );

      expect(refreshes, 1);
      expect(result.cancelled, isTrue);
      expect(result.timedOut, isFalse);
      expect(progressEvents, isEmpty);
    });

    test(
        'resuming after background pause past timeout runs one final refresh and returns completed result',
        () async {
      var now = Duration.zero;
      var paused = true;
      var refreshes = 0;
      final progressStatuses = <String>[];
      final service = CvApiService(
        pollingTimeout: const Duration(seconds: 60),
        pollingClock: () => now,
        pollingDelay: (_) async {
          // Simulate OS suspending the app for 2 minutes, then user resumes.
          now += const Duration(seconds: 120);
          paused = false;
        },
        apiClient: ApiClient(
          httpClient: MockClient((_) async {
            refreshes++;
            return _jsonResponse({
              'data': {
                ..._analysisJson(),
                'ai_status': AiStatus.completed,
              },
            });
          }),
        ),
      );
      final initial = CvAnalysis.fromJson({
        ..._analysisJson(),
        'ai_status': AiStatus.queued,
      });

      final result = await service.pollAnalysis(
        initial,
        isPaused: () => paused,
        onProgress: (a) => progressStatuses.add(a.aiStatus),
      );

      expect(refreshes, 1);
      expect(result.value.aiStatus, AiStatus.completed);
      expect(result.timedOut, isFalse);
      expect(result.cancelled, isFalse);
      expect(progressStatuses, [AiStatus.completed]);
    });

    test(
        'resuming after background pause past timeout returns timedOut when server is still pending',
        () async {
      var now = Duration.zero;
      var paused = true;
      var refreshes = 0;
      final service = CvApiService(
        pollingTimeout: const Duration(seconds: 60),
        pollingClock: () => now,
        pollingDelay: (_) async {
          now += const Duration(seconds: 120);
          paused = false;
        },
        apiClient: ApiClient(
          httpClient: MockClient((_) async {
            refreshes++;
            return _jsonResponse({
              'data': {
                ..._analysisJson(),
                'ai_status': AiStatus.processing,
              },
            });
          }),
        ),
      );
      final initial = CvAnalysis.fromJson({
        ..._analysisJson(),
        'ai_status': AiStatus.queued,
      });

      final result = await service.pollAnalysis(
        initial,
        isPaused: () => paused,
      );

      expect(refreshes, 1);
      expect(result.value.aiStatus, AiStatus.processing);
      expect(result.timedOut, isTrue);
      expect(result.cancelled, isFalse);
    });
  });

  test('preserves the Laravel message for HTTP 429 responses', () async {
    const message =
        'لقد وصلت إلى الحد المؤقت للطلبات. يرجى المحاولة مرة أخرى بعد قليل.';
    final apiClient = ApiClient(
      httpClient: MockClient((request) async {
        return _jsonResponse({
          'message': message,
          'code': 'ai_rate_limit_short',
        }, statusCode: 429);
      }),
    );

    expect(
      () => apiClient.postJson('/cv-analyses', const {}),
      throwsA(
        isA<ApiException>()
            .having(
              (exception) => exception.type,
              'type',
              ApiErrorType.rateLimited,
            )
            .having(
              (exception) => exception.displayMessage,
              'displayMessage',
              message,
            ),
      ),
    );
  });

  group('AuthApiService', () {
    test('logs in and stores the returned token', () async {
      final tokenStore = _MemoryAuthTokenStore();
      final service = AuthApiService(
        tokenStore: tokenStore,
        apiClient: ApiClient(
          httpClient: MockClient((request) async {
            expect(request.method, 'POST');
            expect(request.url.path, '/api/auth/login');

            final payload = jsonDecode(request.body) as Map<String, dynamic>;
            expect(payload['email'], 'salem@example.com');
            expect(payload['password'], 'password123');
            expect(payload['device_name'], 'sirati-mobile');

            return _jsonResponse({'data': _authSessionJson()});
          }),
        ),
      );

      final session = await service.login(
        email: 'salem@example.com',
        password: 'password123',
      );

      expect(session.token, 'plain-text-token');
      expect(session.user.email, 'salem@example.com');
      expect(await tokenStore.readToken(), 'plain-text-token');
    });

    test('registers and stores the returned token', () async {
      final tokenStore = _MemoryAuthTokenStore();
      final service = AuthApiService(
        tokenStore: tokenStore,
        apiClient: ApiClient(
          httpClient: MockClient((request) async {
            expect(request.method, 'POST');
            expect(request.url.path, '/api/auth/register');

            final payload = jsonDecode(request.body) as Map<String, dynamic>;
            expect(payload['name'], 'Salem Sayer');
            expect(payload['password_confirmation'], 'password123');

            return _jsonResponse({'data': _authSessionJson()}, statusCode: 201);
          }),
        ),
      );

      await service.register(
        name: 'Salem Sayer',
        email: 'salem@example.com',
        password: 'password123',
        passwordConfirmation: 'password123',
      );

      expect(await tokenStore.readToken(), 'plain-text-token');
    });

    test('sends bearer token when token provider returns one', () async {
      final apiClient = ApiClient(
        tokenProvider: () async => 'stored-token',
        httpClient: MockClient((request) async {
          expect(request.headers['authorization'], 'Bearer stored-token');
          return _jsonResponse({'data': _analysisJson()});
        }),
      );

      await apiClient.getJson('/cv-analyses/1');
    });
  });
}

http.Response _jsonResponse(Map<String, dynamic> body, {int statusCode = 200}) {
  return http.Response(
    jsonEncode(body),
    statusCode,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

Map<String, dynamic> _analysisJson({
  int id = 1,
  String targetJobTitle = 'Backend Developer',
}) {
  return {
    'id': id,
    'target_job_title': targetJobTitle,
    'original_filename': null,
    'input_method': 'paste',
    'score_total': 82,
    'grade': 'B+',
    'job_match': 85,
    'criteria': [
      {'label': 'Keywords', 'score': 25, 'max': 30},
    ],
    'strengths': ['Strong keyword coverage'],
    'weaknesses': [
      {'priority': 'high', 'issue': 'Missing metrics', 'fix': 'Add numbers'},
    ],
    'keywords_found': ['Laravel', 'API'],
    'keywords_missing': ['Docker'],
    'quick_wins': ['Add Docker'],
    'ai_status': 'not_configured',
    'ai_feedback': null,
    'ai_error': null,
    'created_at': '2026-06-18T08:00:00.000000Z',
    'updated_at': '2026-06-18T08:00:00.000000Z',
  };
}

Map<String, dynamic> _generatedCvJson() {
  return {
    'id': 9,
    'full_name': 'Salem Sayer',
    'email': 'salem@example.com',
    'phone': '+966500000000',
    'linkedin': 'linkedin.com/in/salem',
    'location': 'Riyadh',
    'target_job_title': 'Backend Developer',
    'language': 'en',
    'generated_markdown': '# Salem Sayer\n\n## Experience\nBuilt APIs.',
    'ai_status': 'not_configured',
    'ai_output': null,
    'ai_error': null,
    'score_total': 88,
    'grade': 'A',
    'criteria': [
      {'label': 'Keywords', 'score': 28, 'max': 30},
    ],
    'pdf_url': 'http://localhost:8000/api/generated-cvs/9/pdf',
    'created_at': '2026-06-18T08:00:00.000000Z',
    'updated_at': '2026-06-18T08:00:00.000000Z',
  };
}

Map<String, dynamic> _authSessionJson() {
  return {
    'token': 'plain-text-token',
    'token_type': 'Bearer',
    'user': {
      'id': 5,
      'name': 'Salem Sayer',
      'email': 'salem@example.com',
      'created_at': '2026-06-18T08:00:00.000000Z',
    },
  };
}

class _MemoryAuthTokenStore extends AuthTokenStore {
  String? _token;

  @override
  Future<String?> readToken() async => _token;

  @override
  Future<void> saveToken(String token) async {
    _token = token;
  }

  @override
  Future<void> clearToken() async {
    _token = null;
  }
}

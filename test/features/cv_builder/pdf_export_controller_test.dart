import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sirati/core/network/api_client.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/features/cv_builder/application/pdf_export_controller.dart';
import 'package:sirati/shared/models/cv_template.dart';
import 'package:sirati/shared/models/generated_cv.dart';

GeneratedCv _cv({String language = 'ar'}) => GeneratedCv.fromJson({
      'id': 101,
      'full_name': 'أحمد علي الغامدي',
      'target_job_title': 'مهندس برمجيات',
      'email': 'ahmed@example.com',
      'phone': '+966501112233',
      'language': language,
      'generated_markdown': '# السيرة الذاتية',
      'score_total': 90,
      'grade': 'A',
      'ai_status': 'completed',
    });

const _premium = CvTemplate(
  id: 2,
  slug: 'executive-leadership-brief',
  name: 'Executive',
  nameAr: 'Executive',
  nameEn: 'Executive',
  previewImageUrl: null,
  languageDirection: 'both',
  supportedLanguages: ['ar', 'en'],
  supportedSections: [],
  isDefault: false,
  isPremium: true,
);

class _Shared {
  final calls = <List<XFile>>[];
  final names = <List<String>>[];

  Future<void> call(List<XFile> files,
      {required List<String> fileNameOverrides,
      String? text,
      String? subject,
      Rect? sharePositionOrigin}) async {
    calls.add(files);
    names.add(fileNameOverrides);
  }
}

ApiClient _serving(int status, List<int> body, {List<Uri>? requests}) =>
    ApiClient(
      httpClient: MockClient((req) async {
        requests?.add(req.url);
        return http.Response.bytes(body, status,
            headers: {'content-type': 'application/pdf'});
      }),
    );

List<int> _pdf(Random r) => [
      ...ascii.encode('%PDF-1.${r.nextInt(8)}\n'),
      for (var i = 0; i < r.nextInt(400); i++) r.nextInt(256),
    ];

Uint8List _sizedPdf(int totalBytes, int fillByte) {
  final data = Uint8List(totalBytes);
  final header = ascii.encode('%PDF-1.7\n');
  data.setRange(0, header.length, header);
  data.fillRange(header.length, totalBytes, fillByte);
  return data;
}

void main() {
  final random = Random(19);

  setUp(PdfExportController.clearCache);
  tearDown(PdfExportController.clearCache);

  group('the shared file is the PDF the server sent', () {
    test('any PDF body is shared byte for byte as application/pdf', () async {
      for (var i = 0; i < 40; i++) {
        final body = _pdf(random);
        final shared = _Shared();
        final requests = <Uri>[];
        final language = ['ar', 'en', 'fr', 'ur'][i % 4];
        final controller = PdfExportController(
          apiClient: _serving(200, body, requests: requests),
          cv: _cv(language: language),
          share: shared.call,
        );
        expect(await controller.sharePdf(), isTrue);
        final file = shared.calls.single.single;
        expect(await file.readAsBytes(), body);
        expect(file.mimeType, 'application/pdf');
        expect(shared.names.single.single, endsWith('.pdf'));
        expect(requests.single.queryParameters['language'], language);
        expect(
            requests.single.queryParameters.containsKey('template'), isFalse);
        controller.dispose();
      }
    });

    test('a body that is not a PDF is never shared', () async {
      final bodies = <List<int>>[
        [],
        ascii.encode('%PDF'),
        ascii.encode('%PDf-1.4'),
        ascii.encode(' %PDF-1.4'),
        utf8.encode('<html><body>Login</body></html>'),
        utf8.encode('{"message":"ok"}'),
        for (var i = 0; i < 40; i++)
          [
            for (var j = 0; j < random.nextInt(64); j++) random.nextInt(256),
          ],
      ].where((b) => !(b.length >= 5 &&
          ascii.decode(b.sublist(0, 5), allowInvalid: true) == '%PDF-'));
      for (final body in bodies) {
        final shared = _Shared();
        final controller = PdfExportController(
          apiClient: _serving(200, body),
          cv: _cv(),
          share: shared.call,
        );
        expect(await controller.sharePdf(), isFalse);
        expect(controller.state.status, ExportStatus.notPdf);
        expect(controller.state.pdfBytes, isNull);
        expect(shared.calls, isEmpty);
        controller.dispose();
      }
    });
  });

  group('premium lock comes from the status code', () {
    test('402 is locked whatever the body says; other errors are not',
        () async {
      final bodies = [
        '{"message":"premium"}',
        '{"message":"هذا القالب متاح للمشتركين فقط"}',
        '{"message":"anything"}',
        '',
      ];
      for (final status in [400, 401, 402, 403, 404, 409, 422, 500, 503]) {
        for (final body in bodies) {
          final shared = _Shared();
          final controller = PdfExportController(
            apiClient: _serving(status, utf8.encode(body)),
            cv: _cv(),
            template: _premium,
            share: shared.call,
          );
          expect(await controller.sharePdf(), isFalse);
          expect(controller.state.status,
              status == 402 ? ExportStatus.premiumLocked : ExportStatus.error,
              reason: '$status $body');
          expect(controller.state.apiError?.statusCode, status,
              reason: 'apiError.statusCode should match HTTP $status');
          expect(shared.calls, isEmpty);
          controller.dispose();
        }
      }
    });
  });

  group('typed apiError propagation', () {
    test('propagates network, 401, 422, 429, and 500 ApiException details',
        () async {
      final cases = <(int, ApiErrorType)>[
        (401, ApiErrorType.auth),
        (422, ApiErrorType.validation),
        (429, ApiErrorType.rateLimited),
        (500, ApiErrorType.server),
      ];

      for (final (status, expectedType) in cases) {
        final controller = PdfExportController(
          apiClient: _serving(status, utf8.encode('{"message":"err-$status"}')),
          cv: _cv(),
        );
        expect(await controller.exportPdf(), isFalse);
        expect(controller.state.status, ExportStatus.error);
        expect(controller.state.apiError, isNotNull);
        expect(controller.state.apiError!.statusCode, status);
        expect(controller.state.apiError!.type, expectedType);
        controller.dispose();
      }

      // Network failure
      final offlineClient = ApiClient(
        httpClient: MockClient((_) async {
          throw http.ClientException('offline');
        }),
      );
      final offlineController =
          PdfExportController(apiClient: offlineClient, cv: _cv());
      expect(await offlineController.exportPdf(), isFalse);
      expect(offlineController.state.status, ExportStatus.error);
      expect(offlineController.state.apiError?.type, ApiErrorType.network);
      offlineController.dispose();
    });

    test('clears previous apiError on subsequent successful export', () async {
      var attempt = 0;
      final body = _pdf(random);
      final client = ApiClient(
        httpClient: MockClient((_) async {
          attempt++;
          if (attempt == 1) {
            return http.Response('{"message":"rate limited"}', 429);
          }
          return http.Response.bytes(body, 200);
        }),
      );
      final controller = PdfExportController(apiClient: client, cv: _cv());
      expect(await controller.exportPdf(), isFalse);
      expect(controller.state.apiError?.type, ApiErrorType.rateLimited);

      expect(await controller.exportPdf(), isTrue);
      expect(controller.state.status, ExportStatus.ready);
      expect(controller.state.apiError, isNull);
      controller.dispose();
    });
  });

  group('lifecycle safety, deduplication, and isStillActive guard', () {
    test('dispose mid-download never throws on progress or completion',
        () async {
      final chunks = StreamController<List<int>>();
      final requested = Completer<void>();
      final client =
          ApiClient(httpClient: MockClient.streaming((request, _) async {
        requested.complete();
        return http.StreamedResponse(chunks.stream, 200, contentLength: 20);
      }));
      final shared = _Shared();
      final controller = PdfExportController(
        apiClient: client,
        cv: _cv(),
        share: shared.call,
      );

      final future = controller.sharePdf();
      await requested.future;

      controller.dispose();

      // Emit progress and completion after dispose — must not throw.
      chunks.add(ascii.encode('%PDF-1.7\n'));
      await Future<void>.delayed(Duration.zero);
      chunks.add(List.filled(11, 7));
      await chunks.close();

      expect(await future, isFalse);
      expect(shared.calls, isEmpty);

      // Calling after dispose is a safe no-op.
      expect(await controller.exportPdf(), isFalse);
      expect(await controller.sharePdf(), isFalse);
    });

    test('isStillActive returning false after download aborts without sharing',
        () async {
      final chunks = StreamController<List<int>>();
      final requested = Completer<void>();
      final client =
          ApiClient(httpClient: MockClient.streaming((request, _) async {
        requested.complete();
        return http.StreamedResponse(chunks.stream, 200, contentLength: 16);
      }));
      final shared = _Shared();
      final controller = PdfExportController(
        apiClient: client,
        cv: _cv(),
        share: shared.call,
      );

      var active = true;
      final future = controller.sharePdf(
        isStillActive: () => active,
        cacheKey: 'abort-test-key',
      );
      await requested.future;

      // Simulate user navigating away while download is in progress
      active = false;

      chunks.add(ascii.encode('%PDF-1.7\n1234567'));
      await chunks.close();

      expect(await future, isFalse);
      expect(shared.calls, isEmpty);
      controller.dispose();
    });

    test('deduplicates concurrent exportPdf and sharePdf calls', () async {
      final chunks = StreamController<List<int>>();
      final requested = Completer<void>();
      var requestCount = 0;
      final client =
          ApiClient(httpClient: MockClient.streaming((request, _) async {
        requestCount++;
        if (!requested.isCompleted) requested.complete();
        return http.StreamedResponse(chunks.stream, 200, contentLength: 10);
      }));
      final shared = _Shared();
      final controller = PdfExportController(
        apiClient: client,
        cv: _cv(),
        share: shared.call,
      );

      final f1 = controller.sharePdf();
      final f2 = controller.sharePdf();
      final f3 = controller.exportPdf();
      await requested.future;

      chunks.add(ascii.encode('%PDF-1.7\n0'));
      await chunks.close();

      expect(await f1, isTrue);
      expect(await f2, isTrue);
      expect(await f3, isTrue);
      expect(requestCount, 1);
      expect(shared.calls.length, 1);
      controller.dispose();
    });
  });

  group('static bounded LRU cache', () {
    test('reuses cached PDF bytes across controllers without network call',
        () async {
      final body = _pdf(random);
      final requests = <Uri>[];
      final shared = _Shared();
      const key = '101:v1:default:ar';

      final c1 = PdfExportController(
        apiClient: _serving(200, body, requests: requests),
        cv: _cv(),
        share: shared.call,
      );
      expect(await c1.sharePdf(cacheKey: key), isTrue);
      expect(requests.length, 1);
      c1.dispose();

      // New controller for the same CV + template hits cache immediately
      final c2 = PdfExportController(
        apiClient: _serving(200, body, requests: requests),
        cv: _cv(),
        share: shared.call,
      );
      expect(await c2.sharePdf(cacheKey: key), isTrue);
      expect(requests.length, 1, reason: 'second share should be a cache hit');
      expect(shared.calls.length, 2);
      expect(await shared.calls[1].single.readAsBytes(), body);
      c2.dispose();
    });

    test('evicts least-recently-used entries to stay within 20MB cap',
        () async {
      const eightMb = 8 * 1024 * 1024;
      final pdfA = _sizedPdf(eightMb, 0x41);
      final pdfB = _sizedPdf(eightMb, 0x42);
      final pdfC = _sizedPdf(eightMb, 0x43);

      var hitsA = 0;
      var hitsB = 0;
      var hitsC = 0;

      ApiClient clientFor(Uint8List bytes, void Function() onHit) => ApiClient(
            httpClient: MockClient((_) async {
              onHit();
              return http.Response.bytes(bytes, 200);
            }),
          );

      // Insert A (8MB) and B (8MB) -> total 16MB <= 20MB
      final cA1 = PdfExportController(
        apiClient: clientFor(pdfA, () => hitsA++),
        cv: _cv(),
      );
      expect(await cA1.exportPdf(cacheKey: 'kA'), isTrue);
      cA1.dispose();

      final cB1 = PdfExportController(
        apiClient: clientFor(pdfB, () => hitsB++),
        cv: _cv(),
      );
      expect(await cB1.exportPdf(cacheKey: 'kB'), isTrue);
      cB1.dispose();

      expect(PdfExportController.cachedBytesTotal, 2 * eightMb);
      expect(PdfExportController.cachedEntryCount, 2);

      // Touch A so A becomes MRU and B becomes LRU
      final cA2 = PdfExportController(
        apiClient: clientFor(pdfA, () => hitsA++),
        cv: _cv(),
      );
      expect(await cA2.exportPdf(cacheKey: 'kA'), isTrue);
      expect(hitsA, 1, reason: 'kA should be served from cache');
      cA2.dispose();

      // Insert C (8MB) -> 16MB + 8MB = 24MB > 20MB -> must evict LRU (kB), keep kA and kC
      final cC1 = PdfExportController(
        apiClient: clientFor(pdfC, () => hitsC++),
        cv: _cv(),
      );
      expect(await cC1.exportPdf(cacheKey: 'kC'), isTrue);
      cC1.dispose();

      expect(PdfExportController.cachedBytesTotal,
          lessThanOrEqualTo(PdfExportController.maxCacheBytes));
      expect(PdfExportController.cachedBytesTotal, 2 * eightMb);
      expect(PdfExportController.cachedEntryCount, 2);

      // kA must still be cached (no network call)
      final cA3 = PdfExportController(
        apiClient: clientFor(pdfA, () => hitsA++),
        cv: _cv(),
      );
      expect(await cA3.exportPdf(cacheKey: 'kA'), isTrue);
      expect(hitsA, 1, reason: 'kA should have survived LRU eviction');
      cA3.dispose();

      // kB was evicted (must trigger network call)
      final cB2 = PdfExportController(
        apiClient: clientFor(pdfB, () => hitsB++),
        cv: _cv(),
      );
      expect(await cB2.exportPdf(cacheKey: 'kB'), isTrue);
      expect(hitsB, 2, reason: 'kB should have been evicted as LRU');
      cB2.dispose();

      PdfExportController.clearCache();
      expect(PdfExportController.cachedBytesTotal, 0);
      expect(PdfExportController.cachedEntryCount, 0);
    });
  });

  test('progress follows received chunks', () async {
    final chunks = StreamController<List<int>>();
    final requested = Completer<void>();
    final client =
        ApiClient(httpClient: MockClient.streaming((request, _) async {
      requested.complete();
      return http.StreamedResponse(chunks.stream, 200, contentLength: 20);
    }));
    final controller = PdfExportController(apiClient: client, cv: _cv());
    final progress = <double>[];
    controller.addListener(() => progress.add(controller.state.progress));
    final download = controller.exportPdf();
    await requested.future;
    expect(controller.state.progress, 0);
    chunks.add(ascii.encode('%PDF-'));
    await Future<void>.delayed(Duration.zero);
    expect(controller.state.progress, 0.25);
    chunks.add(List.filled(10, 2));
    await Future<void>.delayed(Duration.zero);
    expect(controller.state.progress, 0.75);
    chunks.add(List.filled(5, 3));
    await chunks.close();
    expect(await download, isTrue);
    expect(progress, containsAllInOrder([0.0, 0.25, 0.75, 1.0]));
    controller.dispose();
  });

  testWidgets(
      'PDF times out at 90 seconds while JSON keeps its 45 second limit',
      (tester) async {
    final transport = _PendingHttpClient();
    final client = ApiClient(httpClient: transport);
    final controller = PdfExportController(apiClient: client, cv: _cv());
    final download = controller.exportPdf();
    Object? jsonError;
    final json = client.getJson('/other').catchError((Object error) {
      jsonError = error;
      return <String, dynamic>{};
    });
    await tester.pump();
    expect(transport.requests, 2);
    await tester.pump(const Duration(seconds: 46));
    expect(jsonError, isNotNull);
    expect(controller.state.status, ExportStatus.downloading);
    await tester.pump(const Duration(seconds: 43));
    expect(controller.state.status, ExportStatus.downloading);
    await tester.pump(const Duration(seconds: 2));
    expect(controller.state.status, ExportStatus.error);
    expect(controller.state.apiError?.type, ApiErrorType.timeout);
    expect(await download, isFalse);
    await json;
    controller.dispose();
  });
}

class _PendingHttpClient extends http.BaseClient {
  int requests = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    requests++;
    return Completer<http.StreamedResponse>().future;
  }
}

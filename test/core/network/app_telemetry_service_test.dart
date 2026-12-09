import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/network/api_client.dart';
import 'package:sirati/core/network/app_telemetry_service.dart';

void main() {
  group('AppTelemetryService', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    test('reports app install once per device and persists install_id', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final sentBodies = <Map<String, dynamic>>[];
      final mockHttp = MockClient((request) async {
        expect(request.url.path, '/api/mobile/app-installs');
        sentBodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(jsonEncode({'recorded': true}), 201);
      });
      final api = ApiClient(
        httpClient: mockHttp,
        tokenProvider: () async => null,
      );

      final first = await AppTelemetryService.reportInstallIfNeeded(
        apiClient: api,
        prefs: prefs,
        platformOverride: 'ios',
      );
      final second = await AppTelemetryService.reportInstallIfNeeded(
        apiClient: api,
        prefs: prefs,
        platformOverride: 'ios',
      );

      expect(first, isTrue);
      expect(second, isFalse);
      expect(sentBodies, hasLength(1));
      expect(sentBodies.single['platform'], 'ios');
      expect(
        RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')
            .hasMatch(sentBodies.single['install_id'] as String),
        isTrue,
      );
    });
  });
}

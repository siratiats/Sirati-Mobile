import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'package:sirati/core/l10n/remote_l10n.dart';
import 'package:sirati/core/network/api_config.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/utils/app_locale.dart';

class ApiClient {
  ApiClient({
    http.Client? httpClient,
    Future<String?> Function()? tokenProvider,
    bool notifyAuthExpired = true,
  })  : _httpClient = httpClient ?? http.Client(),
        _tokenProvider = tokenProvider,
        _notifyAuthExpired = notifyAuthExpired;

  final http.Client _httpClient;
  final Future<String?> Function()? _tokenProvider;
  final bool _notifyAuthExpired;
  static const _timeout = Duration(seconds: 45);

  /// Whether this client attaches a bearer token from a token provider.
  bool get hasTokenProvider => _tokenProvider != null;

  /// Invoked once when an authenticated call returns 401.
  /// Set from app bootstrap (see [AuthSessionGuard]).
  ///
  /// [requestToken] is the bearer token sent with the failed request so a
  /// delayed 401 cannot clear a newer session.
  static Future<void> Function({String? requestToken})? onAuthExpired;

  /// Invoked when an authenticated call returns HTTP 403 with
  /// `code: "email_not_verified"` so the app can redirect to verification.
  static Future<void> Function({String? requestToken})? onEmailNotVerified;

  Future<Map<String, dynamic>> getJson(String path) async {
    final authorized = await _authorizedHeaders();
    final response = await _send(
      () {
        return _httpClient.get(
          ApiConfig.uri(path),
          headers: authorized.headers,
        );
      },
      requestToken: authorized.token,
    );

    return _decodeObject(response);
  }

  Future<List<int>> getBytes(
    String path, {
    Duration receiveTimeout = _timeout,
    void Function(int received, int total)? onReceiveProgress,
  }) async {
    final authorized = await _authorizedHeaders();
    final response = await _send(
      () async {
        final request = http.Request('GET', ApiConfig.uri(path))
          ..headers.addAll(authorized.headers);
        final streamed =
            await _httpClient.send(request).timeout(receiveTimeout);
        final builder = BytesBuilder(copy: false);
        await for (final chunk in streamed.stream.timeout(receiveTimeout)) {
          builder.add(chunk);
          if (streamed.statusCode >= 200 && streamed.statusCode < 300) {
            onReceiveProgress?.call(
                builder.length, streamed.contentLength ?? -1);
          }
        }
        return http.Response.bytes(builder.takeBytes(), streamed.statusCode,
            headers: streamed.headers,
            reasonPhrase: streamed.reasonPhrase,
            request: streamed.request);
      },
      requestToken: authorized.token,
      timeout: receiveTimeout,
    );

    return response.bodyBytes;
  }

  Future<Map<String, dynamic>> postJson(
    String path,
    Map<String, dynamic> body, {
    Map<String, String>? extraHeaders,
  }) async {
    final authorized =
        await _authorizedHeaders(contentType: 'application/json');
    final headers = {...authorized.headers, ...?extraHeaders};
    final response = await _send(
      () {
        return _httpClient.post(
          ApiConfig.uri(path),
          headers: headers,
          body: jsonEncode(body),
        );
      },
      requestToken: authorized.token,
    );

    return _decodeObject(response);
  }

  Future<Map<String, dynamic>> putJson(
    String path,
    Map<String, dynamic> body, {
    Map<String, String>? extraHeaders,
  }) async {
    final authorized =
        await _authorizedHeaders(contentType: 'application/json');
    final headers = {...authorized.headers, ...?extraHeaders};
    final response = await _send(
      () {
        return _httpClient.put(
          ApiConfig.uri(path),
          headers: headers,
          body: jsonEncode(body),
        );
      },
      requestToken: authorized.token,
    );

    return _decodeObject(response);
  }

  Future<Map<String, dynamic>> patchJson(
    String path,
    Map<String, dynamic> body, {
    Map<String, String>? extraHeaders,
  }) async {
    final authorized =
        await _authorizedHeaders(contentType: 'application/json');
    final headers = {...authorized.headers, ...?extraHeaders};
    final response = await _send(
      () {
        return _httpClient.patch(
          ApiConfig.uri(path),
          headers: headers,
          body: jsonEncode(body),
        );
      },
      requestToken: authorized.token,
    );

    return _decodeObject(response);
  }

  Future<Map<String, dynamic>> deleteJson(String path,
      {Map<String, dynamic>? body}) async {
    final authorized = await _authorizedHeaders(
        contentType: body != null ? 'application/json' : null);
    final response = await _send(
      () {
        return _httpClient.delete(
          ApiConfig.uri(path),
          headers: authorized.headers,
          body: body != null ? jsonEncode(body) : null,
        );
      },
      requestToken: authorized.token,
    );

    return _decodeObject(response);
  }

  Future<Map<String, dynamic>> postMultipart(
    String path, {
    required Map<String, String> fields,
    http.MultipartFile? file,
    Map<String, String>? extraHeaders,
  }) async {
    final authorized = await _authorizedHeaders();
    final headers = {...authorized.headers, ...?extraHeaders};
    final response = await _send(
      () async {
        final request = http.MultipartRequest('POST', ApiConfig.uri(path))
          ..headers.addAll(headers)
          ..fields.addAll(fields);

        if (file != null) {
          request.files.add(file);
        }

        final streamedResponse =
            await _httpClient.send(request).timeout(_timeout);
        return http.Response.fromStream(streamedResponse);
      },
      requestToken: authorized.token,
    );

    return _decodeObject(response);
  }

  Future<http.Response> _send(
    Future<http.Response> Function() request, {
    String? requestToken,
    Duration timeout = _timeout,
  }) async {
    try {
      final response = await request().timeout(timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response;
      }

      final exception = _exceptionFromResponse(response);
      // Only HTTP 401 means the session token is invalid/expired.
      // 403 (forbidden / not your resource) must NOT force logout.
      if (response.statusCode == 401 &&
          _tokenProvider != null &&
          _notifyAuthExpired &&
          onAuthExpired != null) {
        // Fire-and-forget; do not block the throw path.
        // ignore: unawaited_futures
        onAuthExpired!(requestToken: requestToken);
      } else if (response.statusCode == 403 &&
          exception.code == 'email_not_verified' &&
          _tokenProvider != null &&
          _notifyAuthExpired &&
          onEmailNotVerified != null) {
        // ignore: unawaited_futures
        onEmailNotVerified!(requestToken: requestToken);
      }
      throw exception;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException.timeout(RemoteL10n.current.sharedErrorTimeoutSubtitle);
    } on FormatException {
      throw ApiException(
        RemoteL10n.current.coreApiErrorBadResponse,
        type: ApiErrorType.unknown,
      );
    } on http.ClientException {
      throw ApiException.network(RemoteL10n.current.sharedErrorNetworkSubtitle);
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException.network(RemoteL10n.current.coreApiErrorUnexpected);
    }
  }

  Map<String, dynamic> _decodeObject(http.Response response) {
    final body = utf8.decode(response.bodyBytes);
    if (body.trim().isEmpty) {
      throw ApiException(
        RemoteL10n.current.coreApiErrorEmptyResponse,
        type: ApiErrorType.unknown,
      );
    }

    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } on FormatException {
      throw ApiException(
        RemoteL10n.current.coreApiErrorBadResponse,
        type: ApiErrorType.unknown,
      );
    }

    throw ApiException(RemoteL10n.current.coreApiErrorBadResponse,
        type: ApiErrorType.unknown);
  }

  Future<({Map<String, String> headers, String? token})> _authorizedHeaders(
      {String? contentType}) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      'X-Sirati-Async': '1',
      // The server writes its messages in this language (#12).
      'X-App-Language': AppLocale.languageCode.value,
    };
    if (contentType != null) {
      headers['Content-Type'] = contentType;
    }

    final token = await _tokenProvider?.call();
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    return (headers: headers, token: token);
  }

  ApiException _exceptionFromResponse(http.Response response) {
    try {
      final decoded = _decodeObject(response);
      final message = decoded['message']?.toString() ??
          (response.statusCode == 413
              ? RemoteL10n.current.atsFileTooLarge(5)
              : RemoteL10n.current.coreApiErrorRequestFailed);
      final rawErrors = decoded['errors'];
      final errors = <String, List<String>>{};

      if (rawErrors is Map<String, dynamic>) {
        rawErrors.forEach((key, value) {
          if (value is List) {
            errors[key] = value.map((item) => item.toString()).toList();
          } else if (value != null) {
            errors[key] = [value.toString()];
          }
        });
      }

      final feature = decoded['feature'];
      final code =
          _nonEmptyString(decoded['code']) ?? _nonEmptyString(decoded['error_code']);
      return ApiException(message,
          statusCode: response.statusCode,
          errors: errors,
          type: _typeFromStatus(response.statusCode),
          feature:
              response.statusCode == 402 && feature is String ? feature : null,
          code: code);
    } on ApiException catch (exception) {
      if (exception.statusCode != null) rethrow;
      return ApiException(
        response.statusCode == 413
            ? RemoteL10n.current.atsFileTooLarge(5)
            : RemoteL10n.current.coreApiErrorStatus(response.statusCode),
        statusCode: response.statusCode,
        type: _typeFromStatus(response.statusCode),
      );
    } catch (_) {
      return ApiException(
        response.statusCode == 413
            ? RemoteL10n.current.atsFileTooLarge(5)
            : RemoteL10n.current.coreApiErrorStatus(response.statusCode),
        statusCode: response.statusCode,
        type: _typeFromStatus(response.statusCode),
      );
    }
  }

  static String? _nonEmptyString(dynamic value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static ApiErrorType _typeFromStatus(int status) {
    if (status == 401 || status == 403) return ApiErrorType.auth;
    if (status == 404) return ApiErrorType.notFound;
    if (status == 413 || status == 422) return ApiErrorType.validation;
    if (status == 429) return ApiErrorType.rateLimited;
    if (status >= 500 && status < 600) return ApiErrorType.server;
    return ApiErrorType.unknown;
  }
}

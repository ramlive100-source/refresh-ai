import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.code,
    required this.message,
    this.requestId,
  });

  final int statusCode;
  final String code;
  final String message;
  final String? requestId;

  bool get isUnauthorized => statusCode == 401;
  bool get isConnectionError => statusCode == 0;
  bool get isDeviceLimitReached => code == 'DEVICE_LIMIT_REACHED';
  bool get isDeviceRevoked => code == 'DEVICE_REVOKED' || code == 'DEVICE_NOT_REGISTERED';
  bool get isQuotaExceeded => code == 'AI_QUOTA_EXCEEDED' || statusCode == 429;
  bool get isServiceStarting => code == 'SERVICE_STARTING';

  @override
  String toString() => 'ApiException($statusCode, $code): $message';
}

typedef TokenProvider = Future<String?> Function({bool forceRefresh});
typedef DeviceHeadersProvider = Future<Map<String, String>> Function();
typedef SessionExpiredCallback = void Function(String reason);
typedef DeviceBlockedCallback = void Function(String code, String message);

class ApiClient {
  ApiClient({
    required this.baseUrlProvider,
    required this.tokenProvider,
    this.deviceHeadersProvider,
    this.onSessionExpired,
    this.onDeviceBlocked,
    http.Client? httpClient,
    http.Client Function()? streamClientFactory,
  })  : _client = httpClient ?? http.Client(),
        _streamClientFactory = streamClientFactory ?? http.Client.new;

  final String Function() baseUrlProvider;
  final TokenProvider tokenProvider;
  final DeviceHeadersProvider? deviceHeadersProvider;
  final SessionExpiredCallback? onSessionExpired;
  final DeviceBlockedCallback? onDeviceBlocked;
  final http.Client _client;
  final http.Client Function() _streamClientFactory;
  final Random _rng = Random();

  Uri _buildUri(String path, [Map<String, String>? query]) {
    final base = baseUrlProvider().trim().replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) {
      throw const ApiException(
        statusCode: 0,
        code: 'backend_not_configured',
        message: 'Backend HTTPS URL is not configured for this build.',
      );
    }
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$base$normalizedPath');
    if (query != null && query.isNotEmpty) {
      return uri.replace(queryParameters: query);
    }
    return uri;
  }

  Future<Map<String, String>> _headers({
    bool authenticated = true,
    bool forceRefresh = false,
    String? overrideToken,
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (authenticated) {
      final token =
          overrideToken ?? await tokenProvider(forceRefresh: forceRefresh);
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
      if (deviceHeadersProvider != null) {
        final devHeaders = await deviceHeadersProvider!();
        headers.addAll(devHeaders);
      }
    }
    return headers;
  }

  Future<dynamic> getJson(
    String path, {
    Map<String, String>? query,
    bool authenticated = true,
  }) =>
      _requestJson('GET', path, query: query, authenticated: authenticated, idempotent: true);

  Future<dynamic> postJson(
    String path, {
    Object? body,
    bool authenticated = true,
    bool idempotent = false,
  }) =>
      _requestJson(
        'POST',
        path,
        body: body,
        authenticated: authenticated,
        idempotent: idempotent,
      );

  Future<dynamic> patchJson(
    String path, {
    Object? body,
    bool authenticated = true,
  }) =>
      _requestJson('PATCH', path, body: body, authenticated: authenticated);

  Future<dynamic> deleteJson(
    String path, {
    bool authenticated = true,
  }) =>
      _requestJson('DELETE', path, authenticated: authenticated);

  bool _isColdStartPath(String path) =>
      path == '/ready' ||
      path == '/health' ||
      path.contains('/auth/sync') ||
      path.contains('/devices/enroll');

  Future<Duration> _retryDelay(int attempt) async {
    final baseMs = 1500 * (1 << attempt);
    final jitterMs = _rng.nextInt(600);
    return Duration(milliseconds: baseMs + jitterMs);
  }

  Future<dynamic> _requestJson(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    bool authenticated = true,
    bool idempotent = false,
    bool retriedAuth = false,
    String? overrideToken,
    int attempt = 0,
  }) async {
    final uri = _buildUri(path, query);
    final headers = await _headers(
      authenticated: authenticated,
      forceRefresh: retriedAuth && overrideToken == null,
      overrideToken: overrideToken,
    );
    final encodedBody = body == null ? null : jsonEncode(body);
    final timeout = _isColdStartPath(path)
        ? const Duration(seconds: 65)
        : (method == 'POST' ? const Duration(seconds: 60) : const Duration(seconds: 35));
    const maxRetries = 2;

    late http.Response response;
    try {
      switch (method) {
        case 'GET':
          response = await _client.get(uri, headers: headers).timeout(timeout);
          break;
        case 'POST':
          response = await _client.post(uri, headers: headers, body: encodedBody).timeout(timeout);
          break;
        case 'PATCH':
          response = await _client.patch(uri, headers: headers, body: encodedBody).timeout(timeout);
          break;
        case 'DELETE':
          response = await _client.delete(uri, headers: headers).timeout(timeout);
          break;
        default:
          throw UnsupportedError('Unsupported HTTP method $method');
      }
    } on TimeoutException {
      if (idempotent && attempt < maxRetries) {
        await Future<void>.delayed(await _retryDelay(attempt));
        return _requestJson(
          method,
          path,
          query: query,
          body: body,
          authenticated: authenticated,
          idempotent: idempotent,
          retriedAuth: retriedAuth,
          attempt: attempt + 1,
        );
      }
      throw const ApiException(
        statusCode: 0,
        code: 'SERVICE_STARTING',
        message: 'REFRESH AI is waking up or timed out. Please wait a moment and retry.',
      );
    } catch (err) {
      if (idempotent && attempt < maxRetries) {
        await Future<void>.delayed(await _retryDelay(attempt));
        return _requestJson(
          method,
          path,
          query: query,
          body: body,
          authenticated: authenticated,
          idempotent: idempotent,
          retriedAuth: retriedAuth,
          attempt: attempt + 1,
        );
      }
      throw ApiException(
        statusCode: 0,
        code: 'connection_error',
        message: 'Unable to reach REFRESH AI server. Check your internet connection ($err).',
      );
    }

    if ((response.statusCode == 502 || response.statusCode == 503 || response.statusCode == 504) &&
        idempotent &&
        attempt < maxRetries &&
        !response.body.contains('auth_not_configured')) {
      await Future<void>.delayed(await _retryDelay(attempt));
      return _requestJson(
        method,
        path,
        query: query,
        body: body,
        authenticated: authenticated,
        idempotent: idempotent,
        retriedAuth: retriedAuth,
        attempt: attempt + 1,
      );
    }

    if (response.statusCode == 401 && authenticated && !retriedAuth) {
      final refreshed = await tokenProvider(forceRefresh: true);
      if (refreshed != null && refreshed.isNotEmpty) {
        return _requestJson(
          method,
          path,
          query: query,
          body: body,
          authenticated: true,
          idempotent: idempotent,
          retriedAuth: true,
          overrideToken: refreshed,
          attempt: attempt,
        );
      }
    }

    if (response.statusCode == 401 && authenticated) {
      final err = _parseError(response);
      onSessionExpired?.call(err.message);
      throw err;
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final err = _parseError(response);
      if (err.isDeviceRevoked && !path.contains('/devices')) {
        onDeviceBlocked?.call(err.code, err.message);
      }
      throw err;
    }

    if (response.body.trim().isEmpty) return null;
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  Future<http.StreamedResponse> openStream({
    required String path,
    required Object body,
    required http.Client streamClient,
    bool retriedAuth = false,
    String? overrideToken,
  }) async {
    final uri = _buildUri(path);
    final headers = await _headers(
      authenticated: true,
      forceRefresh: retriedAuth && overrideToken == null,
      overrideToken: overrideToken,
    );
    headers['Accept'] = 'text/event-stream';

    final req = http.Request('POST', uri)
      ..headers.addAll(headers)
      ..body = jsonEncode(body);

    try {
      final res = await streamClient.send(req).timeout(const Duration(seconds: 65));
      if (res.statusCode == 401 && !retriedAuth) {
        await res.stream.drain<void>();
        final refreshed = await tokenProvider(forceRefresh: true);
        if (refreshed != null && refreshed.isNotEmpty) {
          return await openStream(
            path: path,
            body: body,
            streamClient: streamClient,
            retriedAuth: true,
            overrideToken: refreshed,
          );
        }
      }
      if (res.statusCode == 401) {
        onSessionExpired?.call('Session expired. Please sign in again.');
        throw const ApiException(
          statusCode: 401,
          code: 'unauthorized',
          message: 'Session expired. Please sign in again.',
        );
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        final raw = await res.stream.bytesToString();
        final err = _parseRawError(res.statusCode, raw);
        if (err.isDeviceRevoked) {
          onDeviceBlocked?.call(err.code, err.message);
        }
        throw err;
      }
      return res;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
        statusCode: 0,
        code: 'SERVICE_STARTING',
        message: 'REFRESH AI is waking up or timed out connecting. Please retry shortly.',
      );
    } catch (err) {
      throw ApiException(
        statusCode: 0,
        code: 'connection_error',
        message: 'Could not connect to streaming backend ($err).',
      );
    }
  }

  http.Client createStreamClient() => _streamClientFactory();

  ApiException _parseError(http.Response response) {
    final bodyText = utf8.decode(response.bodyBytes, allowMalformed: true);
    return _parseRawError(response.statusCode, bodyText);
  }

  ApiException _parseRawError(int statusCode, String bodyText) {
    try {
      final decoded = jsonDecode(bodyText);
      if (decoded is Map<String, dynamic> && decoded['error'] is Map<String, dynamic>) {
        final err = decoded['error'] as Map<String, dynamic>;
        return ApiException(
          statusCode: statusCode,
          code: (err['code'] as String?) ?? 'http_$statusCode',
          message: (err['message'] as String?) ?? 'Request failed (HTTP $statusCode).',
          requestId: err['request_id'] as String?,
        );
      }
    } catch (_) {}
    if (statusCode == 502 || statusCode == 503 || statusCode == 504) {
      return ApiException(
        statusCode: statusCode,
        code: 'SERVICE_STARTING',
        message: 'REFRESH AI is waking up. Please wait a moment and retry.',
      );
    }
    return ApiException(
      statusCode: statusCode,
      code: 'http_$statusCode',
      message: 'Backend returned HTTP $statusCode.',
    );
  }
}

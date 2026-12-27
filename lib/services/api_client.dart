import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/api_constants.dart';

class ApiException implements Exception {
  ApiException(
    this.message, {
    required this.statusCode,
    this.errors = const {},
    this.code,
  });
  final String message;
  final int statusCode;
  final Map<String, dynamic> errors;
  final String? code;
  @override
  String toString() => message;
}

/// Shown whenever the phone cannot reach the server at all.
const noInternetMessage =
    'No internet connection. Check your internet and try again.';
const slowServerMessage = 'The server is taking too long. Please try again.';

/// How long one request may take before the worker is told to try again.
const requestTimeout = Duration(seconds: 25);

/// Uploads (photos, PDFs) get longer on slow mobile data.
const uploadTimeout = Duration(seconds: 90);

/// Turns a transport failure into the message a worker should see. Android
/// reports a missing connection as a ClientException that wraps the
/// SocketException, so both read as "no internet".
ApiException transportError(Object error) {
  if (error is TimeoutException) {
    return ApiException(slowServerMessage, statusCode: 0, code: 'timeout');
  }
  final text = error.toString();
  final offline =
      error is SocketException ||
      text.contains('SocketException') ||
      text.contains('Failed host lookup') ||
      text.contains('Network is unreachable') ||
      text.contains('Connection refused');
  return ApiException(
    offline ? noInternetMessage : 'Unable to connect to the server.',
    statusCode: 0,
    code: offline ? 'offline' : 'connection',
  );
}

class ApiClient {
  ApiClient._();
  static final instance = ApiClient._();
  String? _token;

  /// The app's language, sent so sign-in problems come back in it.
  String Function()? language;
  static const _tokenKey = 'auth_token';
  Future<void> initialize() async =>
      _token = (await SharedPreferences.getInstance()).getString(_tokenKey);
  bool get isAuthenticated => _token != null;
  Future<void> setToken(String? value) async {
    _token = value;
    final prefs = await SharedPreferences.getInstance();
    value == null
        ? await prefs.remove(_tokenKey)
        : await prefs.setString(_tokenKey, value);
  }

  Map<String, String> get _headers => {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
    'X-App': 'worker',
    if (language != null) 'X-Locale': language!(),
    if (_token != null) 'Authorization': 'Bearer $_token',
  };
  Map<String, String> _headersFor(Uri uri) {
    final headers = Map<String, String>.from(_headers);
    if (uri.origin != Uri.parse(ApiConstants.baseUrl).origin) {
      headers.remove('Authorization');
    }
    return headers;
  }

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final parsed = Uri.parse(path);
    final uri = parsed.hasScheme
        ? parsed
        : Uri.parse('${ApiConstants.baseUrl}$path');
    if (query == null || query.isEmpty) return uri;
    return uri.replace(
      queryParameters: {
        ...uri.queryParameters,
        ...query.map((key, value) => MapEntry(key, value.toString())),
      },
    );
  }

  Future<Map<String, dynamic>> get(String path, {Map<String, dynamic>? query}) {
    final uri = _uri(path, query);
    return _send('GET', uri, () => http.get(uri, headers: _headersFor(uri)));
  }

  /// Fetches a private non-JSON resource with the current bearer token.
  Future<List<int>> getBytes(String path) async {
    final uri = _uri(path);
    _logRequest('GET', uri, null);
    try {
      final response = await http
          .get(uri, headers: _headersFor(uri))
          .timeout(requestTimeout);
      _logResponse('GET', uri, response);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        String message = 'Unable to open the resume PDF.';
        String? code;
        try {
          final body = Map<String, dynamic>.from(jsonDecode(response.body));
          message = body['message']?.toString().trim().isNotEmpty == true
              ? body['message'].toString()
              : message;
          code = body['code']?.toString();
        } catch (_) {
          // File endpoints can return an empty or HTML error response.
        }
        throw ApiException(
          message,
          statusCode: response.statusCode,
          code: code,
        );
      }
      return response.bodyBytes;
    } on ApiException {
      rethrow;
    } on Exception catch (error) {
      throw transportError(error);
    }
  }

  /// Posts JSON and returns a binary response (used by the resume preview).
  Future<List<int>> postBytes(String path, Map<String, dynamic> body) async {
    final uri = _uri(path);
    _logRequest('POST', uri, body);
    try {
      final response = await http
          .post(uri, headers: _headersFor(uri), body: jsonEncode(body))
          .timeout(requestTimeout);
      _logResponse('POST', uri, response);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        Map<String, dynamic> decoded = {};
        try {
          decoded = Map<String, dynamic>.from(jsonDecode(response.body));
        } catch (_) {}
        throw ApiException(
          decoded['message']?.toString() ?? 'Could not update the preview.',
          statusCode: response.statusCode,
          errors: Map<String, dynamic>.from(decoded['errors'] as Map? ?? {}),
        );
      }
      return response.bodyBytes;
    } on ApiException {
      rethrow;
    } on Exception catch (error) {
      throw transportError(error);
    }
  }

  Future<Map<String, dynamic>> post(String path, [Map<String, dynamic>? body]) {
    final uri = _uri(path);
    return _send(
      'POST',
      uri,
      () => http.post(
        uri,
        headers: _headersFor(uri),
        body: jsonEncode(body ?? {}),
      ),
      body: body,
    );
  }

  Future<Map<String, dynamic>> patch(String path, Map<String, dynamic> body) {
    final uri = _uri(path);
    return _send(
      'PATCH',
      uri,
      () => http.patch(uri, headers: _headersFor(uri), body: jsonEncode(body)),
      body: body,
    );
  }

  Future<Map<String, dynamic>> put(String path, Map<String, dynamic> body) {
    final uri = _uri(path);
    return _send(
      'PUT',
      uri,
      () => http.put(uri, headers: _headersFor(uri), body: jsonEncode(body)),
      body: body,
    );
  }

  Future<Map<String, dynamic>> delete(
    String path, [
    Map<String, dynamic>? body,
  ]) {
    final uri = _uri(path);
    return _send(
      'DELETE',
      uri,
      () => http.delete(
        uri,
        headers: _headersFor(uri),
        body: jsonEncode(body ?? {}),
      ),
      body: body,
    );
  }

  Future<Map<String, dynamic>> multipart(
    String path,
    Map<String, String> fields,
    Map<String, File> files,
  ) async {
    final uri = _uri(path);
    _logRequest('POST MULTIPART', uri, fields);
    final multipartHeaders = _headersFor(uri)..remove('Content-Type');
    final request = http.MultipartRequest('POST', uri)
      ..headers.addAll(multipartHeaders)
      ..fields.addAll(fields);
    for (final entry in files.entries) {
      request.files.add(
        await http.MultipartFile.fromPath(entry.key, entry.value.path),
      );
    }
    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await request.send().timeout(uploadTimeout),
      ).timeout(uploadTimeout);
    } on Exception catch (error) {
      debugPrint('[API] POST MULTIPART $uri -> $error');
      throw transportError(error);
    }
    _logResponse('POST MULTIPART', uri, response);
    return _decode(response);
  }

  Future<Map<String, dynamic>> _send(
    String method,
    Uri uri,
    Future<http.Response> Function() request, {
    Map<String, dynamic>? body,
  }) async {
    _logRequest(method, uri, body);
    final sentWith = _token;
    final http.Response response;
    try {
      response = await request().timeout(requestTimeout);
    } on Exception catch (error) {
      debugPrint('[API] $method $uri -> $error');
      throw transportError(error);
    }
    _logResponse(method, uri, response);
    // A 401 for a session the worker has just ended (logout cleared or
    // swapped the token while this was on its way) is expected: the screen
    // that asked is being closed. Never complete it, or that screen flashes
    // the server's "Unauthenticated." after "Logged out successfully."
    // (QA 3 Dec 2026). A 401 on a live session still surfaces as before.
    if (response.statusCode == 401 && (_token == null || _token != sentWith)) {
      debugPrint('[API] $method $uri -> 401 after sign-out, ignored');
      return Completer<Map<String, dynamic>>().future;
    }
    return _decode(response);
  }

  void _logRequest(String method, Uri uri, Object? body) {
    if (!kDebugMode) return;
    debugPrint('[API REQUEST] $method $uri');
    // Never print the token itself: anyone with the phone's log could use it.
    debugPrint(
      _headersFor(uri).containsKey('Authorization')
          ? '[API AUTH] Bearer token sent'
          : '[API AUTH] No token attached',
    );
    if (body != null) {
      debugPrint('[API REQUEST BODY] ${jsonEncode(_redact(body))}');
    }
  }

  void _logResponse(String method, Uri uri, http.Response response) {
    if (!kDebugMode) return;
    Object? printable = response.body;
    try {
      printable = _redact(jsonDecode(response.body));
    } catch (_) {}
    debugPrint('[API RESPONSE] $method $uri -> ${response.statusCode}');
    debugPrint(
      '[API RESPONSE BODY] ${printable is String ? printable : jsonEncode(printable)}',
    );
  }

  Object? _redact(Object? value) {
    if (value is List) return value.map(_redact).toList();
    if (value is Map) {
      return value.map((key, item) {
        final name = key.toString().toLowerCase();
        final hidden =
            name == 'token' ||
            name == 'otp' ||
            name.contains('aadhaar') ||
            name.contains('pan_number');
        return MapEntry(key.toString(), hidden ? '***' : _redact(item));
      });
    }
    return value;
  }

  Map<String, dynamic> _decode(http.Response response) {
    Map<String, dynamic> body = {};
    if (response.body.isNotEmpty) {
      try {
        body = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      } catch (_) {
        if (response.statusCode >= 400) {
          throw ApiException(
            'Server returned an invalid response.',
            statusCode: response.statusCode,
          );
        }
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final exception = ApiException(
        body['message']?.toString() ?? 'Request failed.',
        statusCode: response.statusCode,
        errors: Map<String, dynamic>.from(body['errors'] as Map? ?? {}),
        code: body['code']?.toString(),
      );
      if (response.statusCode == 503 && exception.code == 'maintenance') {
        AppAvailability.maintenance.value = body;
      }
      throw exception;
    }
    return body;
  }
}

/// Shared by the request layer and the app shell so a maintenance response
/// from any endpoint immediately takes the worker to the safe screen.
class AppAvailability {
  static final maintenance = ValueNotifier<Map<String, dynamic>?>(null);
}

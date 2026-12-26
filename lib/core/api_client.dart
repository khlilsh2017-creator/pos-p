import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  const ApiException(this.message, [this.statusCode]);

  @override
  String toString() => message;
}

/// Exact native Dart implementation of api-client.js v1.0.4:
/// - Primary: https://api.ibnalmukhtar.com
/// - Backup:  https://api2.ibnalmukhtar.com
/// - Optional Custom Server URL
/// - Safe write-timeout protection (never double-posts financial writes)
/// - 60s background primary health recovery check
class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  static const String primaryUrl = 'https://api.ibnalmukhtar.com';
  static const String backupUrl = 'https://api2.ibnalmukhtar.com';

  static const Duration _readTimeout = Duration(seconds: 7);
  static const Duration _authTimeout = Duration(seconds: 7);
  static const Duration _writeTimeout = Duration(seconds: 15);

  static const String _kEndpointIdx = '_apiEndpointIndex_v3';
  static const String _kCustomUrl = 'pos_custom_api_url';
  static const String _kToken = 'pos_token';

  final List<String> _defaultEndpoints = [primaryUrl, backupUrl];
  int _activeIndex = 0;
  String _customUrl = '';
  String _token = '';
  Timer? _healthTimer;

  final ValueNotifier<String> activeServerNotifier = ValueNotifier<String>(primaryUrl);
  VoidCallback? onUnauthorized;

  String get activeBaseUrl {
    if (_customUrl.isNotEmpty) return _customUrl;
    return _defaultEndpoints[_activeIndex];
  }

  String get activeServerLabel {
    if (_customUrl.isNotEmpty) return 'مخصص';
    return _activeIndex == 0 ? 'الأساسي (api)' : 'الاحتياطي (api2)';
  }

  bool get isBackupActive => _customUrl.isEmpty && _activeIndex == 1;
  String get customUrl => _customUrl;
  String get token => _token;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final savedIdx = prefs.getInt(_kEndpointIdx) ?? 0;
    _activeIndex = (savedIdx >= 0 && savedIdx < _defaultEndpoints.length) ? savedIdx : 0;
    _customUrl = (prefs.getString(_kCustomUrl) ?? '').trim().replaceAll(RegExp(r'/+$'), '');
    _token = prefs.getString(_kToken) ?? '';
    activeServerNotifier.value = activeBaseUrl;
    _startHealthMonitor();
  }

  Future<void> setToken(String token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    if (token.isEmpty) {
      await prefs.remove(_kToken);
    } else {
      await prefs.setString(_kToken, token);
    }
  }

  Future<void> setServerIndex(int index) async {
    _customUrl = '';
    _activeIndex = index.clamp(0, _defaultEndpoints.length - 1);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kEndpointIdx, _activeIndex);
    await prefs.remove(_kCustomUrl);
    activeServerNotifier.value = activeBaseUrl;
  }

  Future<void> setCustomUrl(String url) async {
    final cleaned = url.trim().replaceAll(RegExp(r'/+$'), '');
    _customUrl = cleaned;
    final prefs = await SharedPreferences.getInstance();
    if (cleaned.isEmpty) {
      await prefs.remove(_kCustomUrl);
    } else {
      await prefs.setString(_kCustomUrl, cleaned);
    }
    activeServerNotifier.value = activeBaseUrl;
  }

  Future<String> toggleServer() async {
    final next = (_activeIndex + 1) % _defaultEndpoints.length;
    await setServerIndex(next);
    return activeBaseUrl;
  }

  void _startHealthMonitor() {
    _healthTimer?.cancel();
    _healthTimer = Timer.periodic(const Duration(seconds: 60), (_) => _checkPrimaryHealth());
  }

  Future<void> _checkPrimaryHealth() async {
    if (_customUrl.isNotEmpty || _activeIndex == 0) return;
    try {
      final res = await http
          .head(Uri.parse('$primaryUrl/currencies'))
          .timeout(const Duration(seconds: 4));
      if (res.statusCode < 500) {
        await setServerIndex(0);
      }
    } catch (_) {}
  }

  Future<bool> testConnection([String? overrideUrl]) async {
    final base = (overrideUrl ?? activeBaseUrl).trim().replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) return false;
    try {
      final res = await http
          .get(Uri.parse('$base/currencies'))
          .timeout(const Duration(seconds: 5));
      return res.statusCode < 500;
    } catch (_) {
      return false;
    }
  }

  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    String pageName = 'flutter_mobile',
    bool authRequired = true,
  }) async {
    final upper = method.toUpperCase();
    final isAuth = path.startsWith('/auth/') || path.contains('auth/login');
    final isSafe = upper == 'GET' || upper == 'HEAD' || isAuth;
    final isWrite = !isSafe;
    final timeout = isAuth ? _authTimeout : (isWrite ? _writeTimeout : _readTimeout);

    final endpoints = _customUrl.isNotEmpty
        ? [_customUrl]
        : [
            _defaultEndpoints[_activeIndex],
            _defaultEndpoints[(_activeIndex + 1) % _defaultEndpoints.length],
          ];

    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'X-Page-Name': pageName,
    };
    if (authRequired && _token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_token';
    }

    final errors = <String>[];

    for (var i = 0; i < endpoints.length; i++) {
      final base = endpoints[i];
      final fullUrl = path.startsWith('/') ? '$base$path' : '$base/$path';
      final uri = Uri.parse(fullUrl);

      try {
        late http.Response res;
        final encoded = body != null ? jsonEncode(body) : null;

        switch (upper) {
          case 'POST':
            res = await http.post(uri, headers: headers, body: encoded).timeout(timeout);
            break;
          case 'PUT':
            res = await http.put(uri, headers: headers, body: encoded).timeout(timeout);
            break;
          case 'PATCH':
            res = await http.patch(uri, headers: headers, body: encoded).timeout(timeout);
            break;
          case 'DELETE':
            res = await http.delete(uri, headers: headers, body: encoded).timeout(timeout);
            break;
          default:
            res = await http.get(uri, headers: headers).timeout(timeout);
        }

        if (res.statusCode >= 500 && res.statusCode < 600) {
          errors.add('$base: HTTP ${res.statusCode}');
          if (isWrite && res.statusCode == 500 && !isAuth) {
            final parsed = _tryDecode(res.body);
            throw ApiException(
              (parsed is Map ? parsed['error']?.toString() : null) ?? 'خطأ داخلي في الخادم (500)',
              500,
            );
          }
          continue;
        }

        // Persist working endpoint on failover
        if (_customUrl.isEmpty && base != _defaultEndpoints[_activeIndex]) {
          final newIdx = _defaultEndpoints.indexOf(base);
          if (newIdx != -1) {
            await setServerIndex(newIdx);
          }
        }

        if (res.statusCode == 401 && !isAuth) {
          onUnauthorized?.call();
          throw const ApiException('انتهت صلاحية الجلسة، يرجى تسجيل الدخول مجدداً', 401);
        }

        final decoded = _tryDecode(res.body);
        if (res.statusCode >= 400) {
          final msg = (decoded is Map && (decoded['error'] != null || decoded['message'] != null))
              ? (decoded['error'] ?? decoded['message']).toString()
              : 'فشل الطلب (HTTP ${res.statusCode})';
          throw ApiException(msg, res.statusCode);
        }

        return decoded;
      } on TimeoutException {
        errors.add('$base: انتهت المهلة');
        if (isWrite && !isAuth) {
          throw const ApiException(
            'انتهت مهلة الحفظ؛ تم إيقاف الإعادة التلقائية لمنع تكرار العملية المالية. تحقق من القائمة قبل المحاولة مجدداً.',
          );
        }
      } on ApiException {
        rethrow;
      } catch (e) {
        errors.add('$base: $e');
      }
    }

    throw ApiException('تعذر الاتصال بالخادم. تحقق من الإنترنت أو جرّب التبديل للخادم الاحتياطي.\n(${errors.join(' | ')})');
  }

  dynamic _tryDecode(String raw) {
    if (raw.trim().isEmpty) return <String, dynamic>{};
    try {
      return jsonDecode(raw);
    } catch (_) {
      return {'raw': raw};
    }
  }

  Future<dynamic> get(String path, {String pageName = 'flutter_mobile'}) =>
      request(path, method: 'GET', pageName: pageName);

  Future<dynamic> post(String path, Map<String, dynamic> body, {String pageName = 'flutter_mobile'}) =>
      request(path, method: 'POST', body: body, pageName: pageName);

  Future<dynamic> put(String path, Map<String, dynamic> body, {String pageName = 'flutter_mobile'}) =>
      request(path, method: 'PUT', body: body, pageName: pageName);

  Future<dynamic> delete(String path, {Map<String, dynamic>? body, String pageName = 'flutter_mobile'}) =>
      request(path, method: 'DELETE', body: body, pageName: pageName);

  // Offline local JSON cache helpers
  Future<void> saveCache(String key, dynamic data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cache_$key', jsonEncode(data));
    } catch (_) {}
  }

  Future<dynamic> readCache(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('cache_$key');
      if (raw == null || raw.isEmpty) return null;
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }
}

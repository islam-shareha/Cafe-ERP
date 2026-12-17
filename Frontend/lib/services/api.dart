import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config.dart';
import 'http_factory.dart';

class ApiException implements Exception {
  final String message;
  final int? status;
  ApiException(this.message, [this.status]);
  @override
  String toString() => message;
}

/// عميل الـ API: بيكلم سيرفر Express ويدعم الجلسات عبر الكوكيز و x-session-id
class Api {
  Api._();
  static final Api instance = Api._();

  static const _cookieKey = 'session_cookie';
  static const _tokenKey = 'session_token';
  final http.Client _client = createClient();
  String? _cookie;
  String? _token;
  int? activeTenantId;
  void Function()? onUnauthorized;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_tokenKey);
    if (!usesBrowserCookies) {
      _cookie = prefs.getString(_cookieKey);
    }
  }

  Future<void> setToken(String? token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    if (token != null) {
      await prefs.setString(_tokenKey, token);
    } else {
      await prefs.remove(_tokenKey);
    }
  }

  Future<void> clearSession() async {
    _cookie = null;
    _token = null;
    activeTenantId = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    if (!usesBrowserCookies) {
      await prefs.remove(_cookieKey);
    }
  }

  Future<dynamic> get(String path) => _send('GET', path);
  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body ?? {});
  Future<dynamic> put(String path, Object body) => _send('PUT', path, body);
  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<Uint8List> getBytes(String path) async {
    final req = http.Request('GET', Uri.parse('${AppConfig.baseUrl}$path'));
    if (activeTenantId != null) {
      req.headers['x-tenant-id'] = activeTenantId.toString();
    }
    if (_token != null) {
      req.headers['x-session-id'] = _token!;
    }
    if (!usesBrowserCookies && _cookie != null) req.headers['Cookie'] = _cookie!;

    http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req));
    } catch (_) {
      throw ApiException('تعذّر الاتصال بالسيرفر أثناء تحميل الملف');
    }
    if (res.statusCode == 401) onUnauthorized?.call();
    if (res.statusCode >= 400) {
      throw ApiException('فشل تحميل الملف (${res.statusCode})', res.statusCode);
    }
    return res.bodyBytes;
  }

  /// رفع صورة منتج إلى Cloudinary عبر السيرفر (يتم ضغطها وتحويل صيغتها تلقائياً)
  Future<String> uploadImage(Uint8List bytes, String filename) async {
    if (bytes.length > 20 * 1024 * 1024) {
      throw ApiException('حجم الصورة يتجاوز الحد الأقصى المسموح به (20 ميجابايت)');
    }
    final req = http.MultipartRequest('POST', Uri.parse('${AppConfig.baseUrl}/api/upload-image'));
    req.headers['Accept'] = 'application/json';
    if (activeTenantId != null) {
      req.headers['x-tenant-id'] = activeTenantId.toString();
    }
    if (_token != null) {
      req.headers['x-session-id'] = _token!;
    }
    if (!usesBrowserCookies && _cookie != null) req.headers['Cookie'] = _cookie!;
    req.files.add(http.MultipartFile.fromBytes('image', bytes, filename: filename));

    http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req));
    } catch (_) {
      throw ApiException('تعذّر الاتصال بالسيرفر أثناء رفع الصورة');
    }

    dynamic data;
    try {
      data = res.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      data = null;
    }

    if (res.statusCode == 401) onUnauthorized?.call();
    if (res.statusCode >= 400) {
      final msg = (data is Map && data['error'] != null) ? data['error'].toString() : 'فشل رفع الصورة (${res.statusCode})';
      throw ApiException(msg, res.statusCode);
    }
    return (data as Map)['url'].toString();
  }

  Future<dynamic> _send(String method, String path, [Object? body]) async {
    final req = http.Request(method, Uri.parse('${AppConfig.baseUrl}$path'));
    req.headers['Accept'] = 'application/json';
    if (activeTenantId != null) {
      req.headers['x-tenant-id'] = activeTenantId.toString();
    }
    if (_token != null) {
      req.headers['x-session-id'] = _token!;
    }
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    if (!usesBrowserCookies && _cookie != null) req.headers['Cookie'] = _cookie!;

    http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req));
    } catch (_) {
      throw ApiException('تعذّر الاتصال بالسيرفر، تأكد من تشغيل السيرفر المحلي على http://localhost:3000');
    }

    await _saveCookie(res);

    dynamic data;
    try {
      data = res.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      data = null;
    }

    if (res.statusCode == 401) onUnauthorized?.call();
    if (res.statusCode >= 400) {
      final msg = (data is Map && data['error'] != null) ? data['error'].toString() : 'حدث خطأ غير متوقع (${res.statusCode})';
      throw ApiException(msg, res.statusCode);
    }
    return data;
  }

  Future<void> _saveCookie(http.Response res) async {
    if (usesBrowserCookies) return;
    final raw = res.headers['set-cookie'];
    if (raw == null) return;
    final m = RegExp(r'connect\.sid=[^;]+').firstMatch(raw);
    if (m == null) return;
    _cookie = m.group(0);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cookieKey, _cookie!);
  }
}

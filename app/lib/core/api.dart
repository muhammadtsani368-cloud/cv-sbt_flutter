import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Base URL backend Dart. Bisa di-override saat build:
/// `flutter build web --dart-define=API_BASE=http://192.168.1.5:8081`
const String apiBaseUrl =
    String.fromEnvironment('API_BASE', defaultValue: 'http://localhost:8081');

/// Error dari API — [message] selalu Bahasa Indonesia, siap ditampilkan.
class ApiException implements Exception {
  final String message;
  final int status;

  ApiException(this.message, {this.status = 0});

  @override
  String toString() => message;
}

/// Klien HTTP tunggal: JSON, token JWT otomatis, error terpusat.
class ApiClient {
  ApiClient._();

  static final ApiClient instance = ApiClient._();

  String? _token;

  String? get token => _token;

  static const _prefsKey = 'jwt_token';

  /// Muat token tersimpan (dipanggil saat aplikasi start).
  Future<void> loadToken() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_prefsKey);
  }

  Future<void> setToken(String? token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    if (token == null) {
      await prefs.remove(_prefsKey);
    } else {
      await prefs.setString(_prefsKey, token);
    }
  }

  Map<String, String> get _headers => {
        'content-type': 'application/json',
        if (_token != null) 'authorization': 'Bearer $_token',
      };

  /// GET → Map JSON.
  Future<Map<String, dynamic>> get(String path,
      {Map<String, String>? query}) async {
    final uri = Uri.parse('$apiBaseUrl$path').replace(queryParameters: query);
    try {
      final res = await http.get(uri, headers: _headers);
      return _decode(res);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException('Tidak dapat terhubung ke server. Pastikan server berjalan.');
    }
  }

  /// POST JSON body → Map JSON.
  Future<Map<String, dynamic>> post(String path,
      [Map<String, dynamic>? body]) async {
    final uri = Uri.parse('$apiBaseUrl$path');
    try {
      final res = await http.post(uri,
          headers: _headers, body: jsonEncode(body ?? {}));
      return _decode(res);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException('Tidak dapat terhubung ke server. Pastikan server berjalan.');
    }
  }

  /// GET yang mengembalikan mentah (CSV export) → (teks, header).
  Future<(String, Map<String, String>)> getText(String path) async {
    final uri = Uri.parse('$apiBaseUrl$path');
    try {
      final res = await http.get(uri, headers: _headers);
      if (res.statusCode >= 400) {
        throw ApiException(_errorMessage(res), status: res.statusCode);
      }
      return (res.body, res.headers);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException('Tidak dapat terhubung ke server. Pastikan server berjalan.');
    }
  }

  static Map<String, dynamic> _decode(http.Response res) {
    Map<String, dynamic> body;
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      body = decoded is Map<String, dynamic>
          ? decoded
          : <String, dynamic>{'data': decoded};
    } catch (_) {
      body = <String, dynamic>{};
    }

    if (res.statusCode >= 400) {
      throw ApiException(_errorMessage(res), status: res.statusCode);
    }
    return body;
  }

  /// Pesan error server: `{"error": "..."}` (semua endpoint lain).
  static String _errorMessage(http.Response res) {
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is Map) {
        final err = decoded['error'] ?? decoded['message'];
        if (err != null && '$err'.isNotEmpty) return '$err';
      }
    } catch (_) {}
    if (res.statusCode == 401) return 'Sesi Anda telah berakhir. Silakan masuk kembali.';
    if (res.statusCode == 403) return 'Anda tidak memiliki akses.';
    if (res.statusCode == 404) return 'Data tidak ditemukan.';
    return 'Terjadi kesalahan pada server (${res.statusCode}).';
  }
}

/// Singleton singkat.
final api = ApiClient.instance;

/// URL lengkap untuk aset media (gambar produk, bukti bayar).
/// Path mengandung spasi → encode per segmen.
String mediaUrl(String? path) {
  if (path == null || path.isEmpty) return '';
  final encoded = path.split('/').map(Uri.encodeComponent).join('/');
  return '$apiBaseUrl$encoded';
}

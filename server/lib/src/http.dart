import 'dart:convert';

import 'package:mysql1/mysql1.dart';
import 'package:shelf/shelf.dart';

/// Nilai non-standar → JSON.
///
/// mysql1 mengembalikan kolom TEXT sebagai [Blob] (bukan String), dan
/// kolom TIMESTAMP sebagai [DateTime]. Keduanya dinormalkan di sini supaya
/// semua route otomatis aman saat `jsonEncode`.
dynamic _jsonToEncodable(dynamic value) {
  if (value is Blob) return value.toString(); // TEXT → UTF-8 string
  if (value is DateTime) return value.toIso8601String();
  throw JsonUnsupportedObjectError(value);
}

/// Error aplikasi dengan HTTP status — dilempar dari handler, ditangkap
/// oleh `handleErrors` di pipeline.
class ApiException implements Exception {
  final int status;
  final String message;

  ApiException(this.status, this.message);

  factory ApiException.badRequest(String message) => ApiException(400, message);
  factory ApiException.unauthorized(String message) =>
      ApiException(401, message);
  factory ApiException.forbidden(String message) => ApiException(403, message);
  factory ApiException.notFound(String message) => ApiException(404, message);
  factory ApiException.conflict(String message) => ApiException(409, message);
}

Response jsonOk(Object? data, {int status = 200}) {
  return Response(
    status,
    body: jsonEncode(data, toEncodable: _jsonToEncodable),
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

Response jsonError(int status, String message) {
  return jsonOk({'error': message}, status: status);
}

/// Baca body request sebagai JSON map. Body kosong → map kosong.
Future<Map<String, dynamic>> readJson(Request request) async {
  final body = await request.readAsString();
  if (body.trim().isEmpty) return {};
  try {
    final decoded = jsonDecode(body);
    if (decoded is Map<String, dynamic>) return decoded;
    throw FormatException('Body harus berupa JSON object');
  } on FormatException {
    throw ApiException.badRequest('Format JSON tidak valid');
  }
}

/// Baca body sebagai list of JSON (mis. items order).
Future<List<dynamic>> readJsonList(Request request) async {
  final body = await request.readAsString();
  if (body.trim().isEmpty) return [];
  try {
    final decoded = jsonDecode(body);
    if (decoded is List) return decoded;
    throw FormatException('Body harus berupa JSON array');
  } on FormatException {
    throw ApiException.badRequest('Format JSON tidak valid');
  }
}

/// Middleware penangkap error: ApiException → JSON error sesuai status,
/// error lain → 500.
Middleware handleErrors({bool debug = false}) {
  return (Handler innerHandler) {
    return (Request request) async {
      try {
        return await innerHandler(request);
      } on ApiException catch (e) {
        return jsonError(e.status, e.message);
      } catch (e, st) {
        if (debug) {
          print('INTERNAL ERROR: $e\n$st');
        }
        return jsonError(500, 'Terjadi kesalahan pada server');
      }
    };
  };
}

/// Ambil parameter query sebagai int? (`?page=2` → 2).
int? queryInt(Request request, String key) {
  final raw = request.url.queryParameters[key];
  if (raw == null || raw.isEmpty) return null;
  return int.tryParse(raw);
}

/// Ambil parameter query sebagai string? (null jika kosong).
String? queryString(Request request, String key) {
  final raw = request.url.queryParameters[key];
  if (raw == null || raw.trim().isEmpty) return null;
  return raw.trim();
}

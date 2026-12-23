import 'dart:convert';
import 'dart:math';

import 'package:bcrypt/bcrypt.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:shelf/shelf.dart';

import 'app.dart';
import 'http.dart';

/// Hash password dengan bcrypt — cocok dengan hash PHP `password_hash()`.
String hashPassword(String plain) {
  return BCrypt.hashpw(plain, BCrypt.gensalt(prefix: '\$2b', logRounds: 10));
}

/// Verifikasi password terhadap hash bcrypt.
///
/// Hash PHP memakai prefix `$2y$`; sebagian implementasi Dart hanya mengenali
/// `$2a$`/`$2b$`. Algoritmanya identik, jadi prefix dinormalkan dulu.
bool verifyPassword(String plain, String hash) {
  var normalized = hash;
  if (normalized.startsWith('\$2y\$')) {
    normalized = '\$2b\$${normalized.substring(4)}';
  }
  try {
    return BCrypt.checkpw(plain, normalized);
  } catch (_) {
    return false;
  }
}

/// Terbitkan JWT untuk user yang sedang login.
String issueToken({
  required int userId,
  required String role,
  required String name,
  required String email,
}) {
  final jwt = JWT({
    'sub': userId,
    'role': role,
    'name': name,
    'email': email,
  });
  return jwt.sign(SecretKey(App.config.jwtSecret),
      expiresIn: App.config.jwtExpiry);
}

/// Verifikasi JWT. Mengembalikan payload atau null jika tidak valid/kadaluwarsa.
Map<String, dynamic>? verifyToken(String token) {
  try {
    final jwt = JWT.verify(token, SecretKey(App.config.jwtSecret));
    final payload = jwt.payload;
    if (payload is Map) return Map<String, dynamic>.from(payload);
    return null;
  } catch (_) {
    return null;
  }
}

const _authContextKey = 'authPayload';

/// Payload JWT yang sudah diverifikasi (untuk handler setelah `withAuth`).
Map<String, dynamic> authPayload(Request request) =>
    request.context[_authContextKey] as Map<String, dynamic>;

int authUserId(Request request) =>
    int.parse('${authPayload(request)['sub']}');

String authRole(Request request) => '${authPayload(request)['role']}';

String authName(Request request) => '${authPayload(request)['name'] ?? ''}';

String authEmail(Request request) => '${authPayload(request)['email'] ?? ''}';

/// Autentikasi + cek role. Melempar401/403; mengembalikan request dengan
/// payload yang sudah diverifikasi di context.
Request _authenticate(Request request, List<String>? roles) {
  final header = request.headers['authorization'] ?? '';
  final token = header.startsWith('Bearer ') ? header.substring(7).trim() : '';
  final payload = token.isEmpty ? null : verifyToken(token);

  if (payload == null) {
    throw ApiException.unauthorized('Belum login atau sesi sudah berakhir');
  }
  if (roles != null && !roles.contains('${payload['role']}')) {
    throw ApiException.forbidden('Anda tidak memiliki akses ke fitur ini');
  }
  return request.change(context: {_authContextKey: payload});
}

/// Bungkus handler biasa (tanpa parameter route) dengan auth wajib.
Handler withAuth(Handler inner, {List<String>? roles}) {
  return (Request request) => inner(_authenticate(request, roles));
}

/// Versi untuk handler dengan satu parameter route (`/orders/<id>`).
///
/// Harus berupa fungsi2-argumen supaya shelf_router mengirimkan param
/// (jika di-cast jadi `Handler`, param-nya hilang).
dynamic withAuth1(Future<Response> Function(Request, String) inner,
    {List<String>? roles}) {
  return (Request request, String param) =>
      inner(_authenticate(request, roles), param);
}

/// Bungkus handler admin — role wajib `admin`.
Handler withAdmin(Handler inner) =>
    withAuth(inner, roles: const ['admin']);

/// Versi [withAdmin] untuk handler dengan satu parameter route.
dynamic withAdmin1(Future<Response> Function(Request, String) inner) =>
    withAuth1(inner, roles: const ['admin']);

/// Token acak hex sepanjang [bytes] byte (2× panjang sebagai hex).
String randomHexToken(int bytes) {
  final rng = Random.secure();
  final data = List<int>.generate(bytes, (_) => rng.nextInt(256));
  return data.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// Encode UTF-8 → base64url tanpa padding (untuk JSON body aman URL).
String base64UrlEncodeUtf8(String input) {
  return base64Url.encode(utf8.encode(input)).replaceAll('=', '');
}

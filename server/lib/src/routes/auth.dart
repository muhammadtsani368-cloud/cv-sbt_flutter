import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../app.dart';
import '../auth.dart';
import '../http.dart';

/// Bentuk user yang aman dikirim ke client (tanpa hash/token).
Map<String, dynamic> publicUser(Map<String, dynamic> u) => {
      'id': u['id'],
      'full_name': u['full_name'],
      'email': u['email'],
      'phone_number': u['phone_number'],
      'user_type': u['user_type'],
      'status': u['status'],
      'created_at': u['created_at'],
    };

final RegExp _emailRe = RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$');

bool _validEmail(String v) => _emailRe.hasMatch(v);

/// Route autentikasi: login, register, lupa/reset password, profile dasar.
Router authRoutes() {
  final r = Router()
    ..post('/api/auth/login', _login)
    ..post('/api/auth/register', _register)
    ..post('/api/auth/forgot-password', _forgotPassword)
    ..post('/api/auth/reset-password', _resetPassword)
    ..get('/api/auth/me', withAuth(_me));
  return r;
}

Future<Response> _login(Request request) async {
  final body = await readJson(request);
  final email = '${body['email'] ?? ''}'.trim().toLowerCase();
  final password = '${body['password'] ?? ''}';

  if (!_validEmail(email)) {
    throw ApiException.badRequest('Email wajib diisi dengan format yang benar');
  }
  if (password.length < 6) {
    throw ApiException.badRequest('Password minimal 6 karakter');
  }

  final row = await App.db.queryOne(
    'SELECT * FROM users WHERE email = ? AND status = ?',
    [email, 'active'],
  );

  if (row == null || !verifyPassword(password, '${row['password_hash']}')) {
    throw ApiException.unauthorized('Email atau password salah.');
  }

  final user = row.toColumnMap();
  return jsonOk({
    'token': issueToken(
      userId: user['id'] as int,
      role: '${user['user_type']}',
      name: '${user['full_name']}',
      email: '${user['email']}',
    ),
    'user': publicUser(user),
  });
}

Future<Response> _register(Request request) async {
  final body = await readJson(request);

  final fullName = '${body['full_name'] ?? ''}'.trim();
  final email = '${body['email'] ?? ''}'.trim().toLowerCase();
  final password = '${body['password'] ?? ''}';
  final userType = '${body['user_type'] ?? ''}'.trim();
  final phone = '${body['phone'] ?? body['phone_number'] ?? ''}'.trim();

  // Validasi umum (aturan sama dengan CI4)
  if (fullName.length < 3 || fullName.length > 100) {
    throw ApiException.badRequest('Nama lengkap harus 3-100 karakter');
  }
  if (!_validEmail(email)) {
    throw ApiException.badRequest('Email wajib diisi dengan format yang benar');
  }
  if (password.length < 6) {
    throw ApiException.badRequest('Password minimal 6 karakter');
  }
  if (userType != 'individual' && userType != 'corporate') {
    throw ApiException.badRequest('Jenis akun harus individual atau corporate');
  }
  if (phone.length > 20) {
    throw ApiException.badRequest('Nomor telepon maksimal 20 karakter');
  }

  // Validasi data profil sesuai jenis akun
  if (userType == 'individual') {
    final address = '${body['address'] ?? ''}'.trim();
    if (address.isEmpty) {
      throw ApiException.badRequest('Alamat wajib diisi');
    }
  } else {
    final companyName = '${body['company_name'] ?? ''}'.trim();
    final companyAddress = '${body['company_address'] ?? ''}'.trim();
    final picName = '${body['pic_name'] ?? ''}'.trim();
    if (companyName.length < 3 || companyName.length > 100) {
      throw ApiException.badRequest('Nama perusahaan harus 3-100 karakter');
    }
    if (companyAddress.isEmpty) {
      throw ApiException.badRequest('Alamat perusahaan wajib diisi');
    }
    if (picName.length < 3 || picName.length > 100) {
      throw ApiException
          .badRequest('Nama PIC (penanggung jawab) harus 3-100 karakter');
    }
  }

  final userId = await App.db.transaction((tx) async {
    final dup =
        await tx.queryOne('SELECT id FROM users WHERE email = ?', [email]);
    if (dup != null) {
      throw ApiException.conflict('Email sudah terdaftar');
    }

    final newId = await tx.execute(
      'INSERT INTO users (email, password_hash, full_name, phone_number, '
      'user_type, status, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, NOW(), NOW())',
      [email, hashPassword(password), fullName, phone, userType, 'active'],
    );

    if (userType == 'individual') {
      await tx.execute(
        'INSERT INTO individual_customers '
        '(user_id, address, city, postal_code, company_name, company_address) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        [
          newId,
          '${body['address'] ?? ''}'.trim(),
          _s(body['city']),
          _s(body['postal_code']),
          _s(body['company_name']),
          _s(body['company_address']),
        ],
      );
    } else {
      await tx.execute(
        'INSERT INTO corporate_customers '
        '(user_id, company_name, company_address, city, postal_code, '
        'pic_name, pic_phone, pic_email, tax_id) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          newId,
          '${body['company_name'] ?? ''}'.trim(),
          '${body['company_address'] ?? ''}'.trim(),
          _s(body['city']),
          _s(body['postal_code']),
          '${body['pic_name'] ?? ''}'.trim(),
          _s(body['pic_phone']),
          _s(body['pic_email']),
          _s(body['tax_id']),
        ],
      );
    }
    return newId;
  });

  return jsonOk({
    'token': issueToken(
      userId: userId,
      role: userType,
      name: fullName,
      email: email,
    ),
    'user': {
      'id': userId,
      'full_name': fullName,
      'email': email,
      'phone_number': phone.isEmpty ? null : phone,
      'user_type': userType,
      'status': 'active',
    },
  }, status: 201);
}

Future<Response> _forgotPassword(Request request) async {
  final body = await readJson(request);
  final email = '${body['email'] ?? ''}'.trim().toLowerCase();

  if (!_validEmail(email)) {
    throw ApiException.badRequest('Email wajib diisi dengan format yang benar');
  }

  final user =
      await App.db.queryOne('SELECT id FROM users WHERE email = ?', [email]);
  if (user == null) {
    throw ApiException.notFound('Email tidak ditemukan dalam sistem.');
  }

  final token = randomHexToken(32);
  await App.db.execute(
    'UPDATE users SET password_reset_token = ?, '
    'reset_token_expires = DATE_ADD(NOW(), INTERVAL 1 HOUR), '
    'updated_at = NOW() WHERE id = ?',
    [token, user['id']],
  );

  // PHP lama juga mengembalikan token langsung (belum ada worker email).
  return jsonOk({
    'token': token,
    'message':
        'Token verifikasi telah dibuat. Gunakan token berikut untuk reset password.',
  });
}

Future<Response> _resetPassword(Request request) async {
  final body = await readJson(request);
  final token = '${body['token'] ?? ''}'.trim();
  final password = '${body['password'] ?? ''}';
  final confirm = '${body['password_confirm'] ?? body['password_confirmation'] ?? body['confirm'] ?? ''}';

  if (token.isEmpty) {
    throw ApiException.badRequest('Token wajib diisi');
  }
  if (password.length < 6) {
    throw ApiException.badRequest('Password minimal 6 karakter');
  }
  if (password != confirm) {
    throw ApiException.badRequest('Konfirmasi password tidak sama');
  }

  final user = await App.db.queryOne(
    'SELECT id FROM users WHERE password_reset_token = ? '
    'AND reset_token_expires > NOW()',
    [token],
  );
  if (user == null) {
    throw ApiException.badRequest(
        'Token tidak valid atau telah kedaluwarsa. Silakan minta token baru.');
  }

  await App.db.execute(
    'UPDATE users SET password_hash = ?, password_reset_token = NULL, '
    'reset_token_expires = NULL, updated_at = NOW() WHERE id = ?',
    [hashPassword(password), user['id']],
  );

  return jsonOk(
      {'message': 'Kata sandi berhasil diatur ulang. Silakan masuk.'});
}

Future<Response> _me(Request request) async {
  final id = authUserId(request);
  final user = await App.db.queryOne('SELECT * FROM users WHERE id = ?', [id]);
  if (user == null) {
    throw ApiException.unauthorized('Akun tidak ditemukan');
  }

  final u = user.toColumnMap();
  Map<String, dynamic>? profile;
  if (u['user_type'] == 'individual') {
    final p = await App.db.queryOne(
        'SELECT * FROM individual_customers WHERE user_id = ?', [id]);
    if (p != null) profile = p.toColumnMap();
  } else if (u['user_type'] == 'corporate') {
    final p = await App.db.queryOne(
        'SELECT * FROM corporate_customers WHERE user_id = ?', [id]);
    if (p != null) profile = p.toColumnMap();
  }

  return jsonOk({'user': publicUser(u), 'profile': profile});
}

/// Helper: nilai string dari body, null jika kosong.
String? _s(dynamic v) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? null : s;
}

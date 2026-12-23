import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../app.dart';
import '../auth.dart';
import '../http.dart';
import 'auth.dart' show publicUser;

/// Route profil — logika sama dengan `Profile.php`.
Router profileRoutes() {
  final r = Router()
    ..get('/api/profile', withAuth(_index))
    ..post('/api/profile', withAuth(_update))
    ..post('/api/profile/change-password', withAuth(_changePassword));
  return r;
}

Future<Response> _index(Request request) async {
  // Sama dengan /api/auth/me.
  final id = authUserId(request);
  final user = await App.db.queryOne('SELECT * FROM users WHERE id = ?', [id]);
  if (user == null) {
    throw ApiException.unauthorized('Akun tidak ditemukan');
  }
  final u = user.toColumnMap();

  Map<String, dynamic>? profile;
  if (u['user_type'] == 'individual') {
    final p = await App.db.queryOne(
      'SELECT * FROM individual_customers WHERE user_id = ?',
      [id],
    );
    if (p != null) profile = p.toColumnMap();
  } else if (u['user_type'] == 'corporate') {
    final p = await App.db.queryOne(
      'SELECT * FROM corporate_customers WHERE user_id = ?',
      [id],
    );
    if (p != null) profile = p.toColumnMap();
  }

  return jsonOk({'user': publicUser(u), 'profile': profile});
}

Future<Response> _update(Request request) async {
  final userId = authUserId(request);
  final body = await readJson(request);

  final fullName = '${body['full_name'] ?? ''}'.trim();
  final email = '${body['email'] ?? ''}'.trim().toLowerCase();
  final phone = '${body['phone_number'] ?? ''}'.trim();

  if (fullName.length < 3 || fullName.length > 100) {
    throw ApiException.badRequest('Nama lengkap harus 3-100 karakter');
  }
  if (email.isEmpty || email.length > 100 || !email.contains('@')) {
    throw ApiException.badRequest('Email tidak valid');
  }
  if (phone.length > 20) {
    throw ApiException.badRequest('Nomor telepon maksimal 20 karakter');
  }

  await App.db.transaction((tx) async {
    final dup = await tx.queryOne(
      'SELECT id FROM users WHERE email = ? AND id != ?',
      [email, userId],
    );
    if (dup != null) {
      throw ApiException.conflict('Email sudah digunakan oleh akun lain.');
    }

    final user = await tx.queryOne('SELECT user_type FROM users WHERE id = ?',
        [userId]);
    if (user == null) {
      throw ApiException.unauthorized('Akun tidak ditemukan');
    }
    final userType = '${user['user_type']}';

    await tx.execute(
      'UPDATE users SET full_name = ?, email = ?, phone_number = ?, '
      'updated_at = NOW() WHERE id = ?',
      [fullName, email, phone.isEmpty ? null : phone, userId],
    );

    if (userType == 'individual') {
      final existing = await tx.queryOne(
        'SELECT id FROM individual_customers WHERE user_id = ?',
        [userId],
      );
      if (existing != null) {
        await tx.execute(
          'UPDATE individual_customers SET address = ?, city = ?, '
          'postal_code = ? WHERE user_id = ?',
          [
            '${body['address'] ?? ''}'.trim(),
            _s(body['city']),
            _s(body['postal_code']),
            userId,
          ],
        );
      } else {
        await tx.execute(
          'INSERT INTO individual_customers '
          '(user_id, address, city, postal_code) VALUES (?, ?, ?, ?)',
          [
            userId,
            '${body['address'] ?? ''}'.trim(),
            _s(body['city']),
            _s(body['postal_code']),
          ],
        );
      }
    } else if (userType == 'corporate') {
      final existing = await tx.queryOne(
        'SELECT id FROM corporate_customers WHERE user_id = ?',
        [userId],
      );
      if (existing != null) {
        await tx.execute(
          'UPDATE corporate_customers SET company_name = ?, '
          'company_address = ?, city = ?, postal_code = ?, pic_name = ?, '
          'pic_phone = ?, pic_email = ?, tax_id = ? WHERE user_id = ?',
          [
            _s(body['company_name']),
            _s(body['company_address']),
            _s(body['city']),
            _s(body['postal_code']),
            _s(body['pic_name']),
            _s(body['pic_phone']),
            _s(body['pic_email']),
            _s(body['tax_id']),
            userId,
          ],
        );
      } else {
        await tx.execute(
          'INSERT INTO corporate_customers '
          '(user_id, company_name, company_address, city, postal_code, '
          'pic_name, pic_phone, pic_email, tax_id) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [
            userId,
            _s(body['company_name']),
            _s(body['company_address']),
            _s(body['city']),
            _s(body['postal_code']),
            _s(body['pic_name']),
            _s(body['pic_phone']),
            _s(body['pic_email']),
            _s(body['tax_id']),
          ],
        );
      }
    }
  });

  return jsonOk({'message': 'Profil berhasil diperbarui.'});
}

Future<Response> _changePassword(Request request) async {
  final userId = authUserId(request);
  final body = await readJson(request);

  final current = '${body['current_password'] ?? ''}';
  final newPassword = '${body['new_password'] ?? ''}';
  final confirm = '${body['confirm_password'] ?? ''}';

  if (newPassword.length < 6 || newPassword.length > 255) {
    throw ApiException.badRequest(
        'Password tidak valid. Minimal 6 karakter dan konfirmasi harus cocok.');
  }
  if (newPassword != confirm) {
    throw ApiException.badRequest(
        'Password tidak valid. Minimal 6 karakter dan konfirmasi harus cocok.');
  }

  final user = await App.db.queryOne(
    'SELECT password_hash FROM users WHERE id = ?',
    [userId],
  );
  if (user == null) {
    throw ApiException.unauthorized('Akun tidak ditemukan');
  }
  if (!verifyPassword(current, '${user['password_hash']}')) {
    throw ApiException.badRequest('Password lama salah.');
  }

  await App.db.execute(
    'UPDATE users SET password_hash = ?, updated_at = NOW() WHERE id = ?',
    [hashPassword(newPassword), userId],
  );

  return jsonOk({'message': 'Password berhasil diubah.'});
}

String? _s(dynamic v) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? null : s;
}

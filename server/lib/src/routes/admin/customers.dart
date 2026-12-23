import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../app.dart';
import '../../auth.dart';
import '../../http.dart';
import '../auth.dart' show publicUser;

/// Manajemen pelanggan admin — logika sama dengan `Admin/Customers.php`.
Router adminCustomerRoutes() {
  final r = Router()
    ..get('/api/admin/customers', withAdmin(_index))
    ..get('/api/admin/customers/<id>', withAdmin1(_detail))
    ..post('/api/admin/customers/<id>', withAdmin1(_update))
    ..post('/api/admin/customers/<id>/toggle-status', withAdmin1(_toggleStatus))
    ..post('/api/admin/customers/<id>/reset-password',
        withAdmin1(_resetPassword))
    ..post('/api/admin/customers/<id>/delete', withAdmin1(_delete));
  return r;
}

// ------------------------------------------------------------------ index

Future<Response> _index(Request request) async {
  final keyword = queryString(request, 'keyword');
  final userType = queryString(request, 'user_type');

  final where = <String>["user_type != 'admin'"];
  final params = <Object?>[];

  if (keyword != null && keyword.isNotEmpty) {
    final like = '%${_escapeLike(keyword)}%';
    where.add('(full_name LIKE ? OR email LIKE ?)');
    params.addAll([like, like]);
  }
  if (userType != null && userType.isNotEmpty) {
    where.add('user_type = ?');
    params.add(userType);
  }

  final rows = await App.db.query(
    'SELECT * FROM users WHERE ${where.join(' AND ')} '
    'ORDER BY created_at DESC',
    params,
  );

  return jsonOk({
    'customers': [
      for (final r in rows) publicUser(r.toColumnMap()),
    ],
  });
}

// ----------------------------------------------------------------- detail

Future<Response> _detail(Request request, String id) async {
  final u = await _findCustomer(id);

  Map<String, dynamic>? profile;
  if (u['user_type'] == 'individual') {
    final p = await App.db.queryOne(
      'SELECT * FROM individual_customers WHERE user_id = ?',
      [u['id']],
    );
    profile = p?.toColumnMap();
  } else if (u['user_type'] == 'corporate') {
    final p = await App.db.queryOne(
      'SELECT * FROM corporate_customers WHERE user_id = ?',
      [u['id']],
    );
    profile = p?.toColumnMap();
  }

  return jsonOk({'customer': publicUser(u), 'profile': profile});
}

// ----------------------------------------------------------------- update

Future<Response> _update(Request request, String id) async {
  final u = await _findCustomer(id);
  final userId = u['id'] as int;
  final body = await readJson(request);

  final fullName = '${body['full_name'] ?? ''}'.trim();
  final email = '${body['email'] ?? ''}'.trim().toLowerCase();
  final phone = '${body['phone_number'] ?? ''}'.trim();

  if (fullName.length < 3 || fullName.length > 100) {
    throw ApiException.badRequest('Nama lengkap harus3-100 karakter');
  }
  if (email.isEmpty || email.length > 100 || !email.contains('@')) {
    throw ApiException.badRequest('Email tidak valid');
  }
  if (phone.length > 20) {
    throw ApiException.badRequest('Nomor telepon maksimal20 karakter');
  }

  await App.db.transaction((tx) async {
    final dup = await tx.queryOne(
      'SELECT id FROM users WHERE email = ? AND id != ?',
      [email, userId],
    );
    if (dup != null) {
      throw ApiException.conflict('Email sudah digunakan oleh akun lain.');
    }

    await tx.execute(
      'UPDATE users SET full_name = ?, email = ?, phone_number = ?, '
      'updated_at = NOW() WHERE id = ?',
      [fullName, email, phone.isEmpty ? null : phone, userId],
    );

    final userType = '${u['user_type']}';
    if (userType == 'individual') {
      final existing = await tx.queryOne(
        'SELECT id FROM individual_customers WHERE user_id = ?',
        [userId],
      );
      final profileData = [
        _req(body['address']), // kolom NOT NULL
        _s(body['city']),
        _s(body['postal_code']),
      ];
      if (existing != null) {
        await tx.execute(
          'UPDATE individual_customers SET address = ?, city = ?, '
          'postal_code = ? WHERE user_id = ?',
          [...profileData, userId],
        );
      } else {
        await tx.execute(
          'INSERT INTO individual_customers (user_id, address, city, '
          'postal_code) VALUES (?, ?, ?, ?)',
          [userId, ...profileData],
        );
      }
    } else if (userType == 'corporate') {
      final existing = await tx.queryOne(
        'SELECT id FROM corporate_customers WHERE user_id = ?',
        [userId],
      );
      final profileData = [
        _req(body['company_name']), // kolom NOT NULL
        _req(body['company_address']), // kolom NOT NULL
        _s(body['city']),
        _s(body['postal_code']),
        _req(body['pic_name']), // kolom NOT NULL
        _s(body['pic_phone']),
        _s(body['pic_email']),
        _s(body['tax_id']),
      ];
      if (existing != null) {
        await tx.execute(
          'UPDATE corporate_customers SET company_name = ?, '
          'company_address = ?, city = ?, postal_code = ?, pic_name = ?, '
          'pic_phone = ?, pic_email = ?, tax_id = ? WHERE user_id = ?',
          [...profileData, userId],
        );
      } else {
        await tx.execute(
          'INSERT INTO corporate_customers (user_id, company_name, '
          'company_address, city, postal_code, pic_name, pic_phone, '
          'pic_email, tax_id) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [userId, ...profileData],
        );
      }
    }
  });

  return jsonOk({'message': 'Data pelanggan berhasil diperbarui.'});
}

// ------------------------------------------------------------ toggleStatus

Future<Response> _toggleStatus(Request request, String id) async {
  final u = await _findCustomer(id);
  final newStatus = u['status'] == 'active' ? 'inactive' : 'active';

  await App.db.execute(
    'UPDATE users SET status = ?, updated_at = NOW() WHERE id = ?',
    [newStatus, u['id']],
  );
  return jsonOk({
    'message': 'Status pelanggan berhasil diperbarui.',
    'status': newStatus,
  });
}

// ----------------------------------------------------------- resetPassword

Future<Response> _resetPassword(Request request, String id) async {
  final u = await _findCustomer(id);
  final body = await readJson(request);
  final newPassword = '${body['new_password'] ?? ''}';
  final confirm = '${body['confirm_password'] ?? ''}';

  if (newPassword.length < 6 || newPassword.length > 255) {
    throw ApiException.badRequest(
      'Password baru tidak valid. Minimal6 karakter dan konfirmasi harus cocok.',
    );
  }
  if (newPassword != confirm) {
    throw ApiException.badRequest(
      'Password baru tidak valid. Minimal6 karakter dan konfirmasi harus cocok.',
    );
  }

  await App.db.execute(
    'UPDATE users SET password_hash = ?, updated_at = NOW() WHERE id = ?',
    [hashPassword(newPassword), u['id']],
  );
  return jsonOk({'message': 'Password pelanggan berhasil direset.'});
}

// ----------------------------------------------------------------- delete

Future<Response> _delete(Request request, String id) async {
  final u = await _findCustomer(id);
  // PHP: 'delete' = nonaktifkan akun (bukan hapus permanen).
  await App.db.execute(
    "UPDATE users SET status = 'inactive', updated_at = NOW() WHERE id = ?",
    [u['id']],
  );
  return jsonOk({'message': 'Akun pelanggan berhasil dinonaktifkan.'});
}

// --------------------------------------------------------------- helpers

/// Cari user non-admin atau lempar404 (persis guard PHP).
Future<Map<String, dynamic>> _findCustomer(String id) async {
  final userId = int.tryParse(id);
  if (userId == null || userId <= 0) {
    throw ApiException.badRequest('ID pelanggan tidak valid');
  }
  final row = await App.db.queryOne('SELECT * FROM users WHERE id = ?', [
    userId,
  ]);
  if (row == null || row['user_type'] == 'admin') {
    throw ApiException.notFound('Pelanggan tidak ditemukan.');
  }
  return row.toColumnMap();
}

String _escapeLike(String s) {
  return s
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}

String? _s(dynamic v) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? null : s;
}

/// Untuk kolom NOT NULL — kosong menjadi string kosong (bukan NULL),
/// sama seperti PHP yang selalu mengirim nilai form (input kosong = '').
String _req(dynamic v) => '${v ?? ''}'.trim();

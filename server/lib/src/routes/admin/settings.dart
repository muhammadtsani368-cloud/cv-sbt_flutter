import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../app.dart';
import '../../auth.dart';
import '../../http.dart';

/// Pengaturan admin — logika sama dengan `Admin/Dashboard.php`
/// (saveSettings, loadSettings, changePasswordFromSettings, closeSession).
Router adminSettingRoutes() {
  final r = Router()
    ..get('/api/admin/settings', withAdmin(_load))
    ..post('/api/admin/settings', withAdmin(_save))
    ..post('/api/admin/settings/change-password', withAdmin(_changePassword))
    ..post('/api/admin/settings/close-session', withAdmin(_closeSession));
  return r;
}

Future<Response> _load(Request request) async {
  final rows = await App.db.query(
    'SELECT setting_key, setting_value FROM user_settings WHERE user_id = ?',
    [authUserId(request)],
  );
  final settings = <String, dynamic>{
    for (final r in rows) '${r['setting_key']}': r['setting_value'],
  };
  return jsonOk({'settings': settings});
}

Future<Response> _save(Request request) async {
  final body = await readJson(request);
  final key = '${body['key'] ?? ''}'.trim();
  final value = '${body['value'] ?? ''}';

  if (key.isEmpty || key.length > 100) {
    throw ApiException.badRequest('Key pengaturan tidak valid.');
  }

  final userId = authUserId(request);
  final existing = await App.db.queryOne(
    'SELECT id FROM user_settings WHERE user_id = ? AND setting_key = ?',
    [userId, key],
  );

  if (existing != null) {
    await App.db.execute(
      'UPDATE user_settings SET setting_value = ?, updated_at = NOW() '
      'WHERE user_id = ? AND setting_key = ?',
      [value, userId, key],
    );
  } else {
    await App.db.execute(
      'INSERT INTO user_settings (user_id, setting_key, setting_value, '
      'created_at, updated_at) VALUES (?, ?, ?, NOW(), NOW())',
      [userId, key, value],
    );
  }

  return jsonOk({'success': true});
}

Future<Response> _changePassword(Request request) async {
  final body = await readJson(request);
  final current = '${body['current_password'] ?? ''}';
  final newPassword = '${body['new_password'] ?? ''}';

  // Aturan PHP dari settings: minimal8 karakter.
  if (newPassword.length < 8) {
    return jsonOk({'success': false, 'message': 'Kata sandi baru minimal8 karakter.'});
  }

  final userId = authUserId(request);
  final user = await App.db.queryOne('SELECT * FROM users WHERE id = ?', [
    userId,
  ]);
  if (user == null) {
    return jsonOk({'success': false, 'message': 'Akun tidak ditemukan.'});
  }
  if (!verifyPassword(current, '${user['password_hash']}')) {
    return jsonOk({'success': false, 'message': 'Kata sandi saat ini salah.'});
  }

  await App.db.execute(
    'UPDATE users SET password_hash = ?, updated_at = NOW() WHERE id = ?',
    [hashPassword(newPassword), userId],
  );
  return jsonOk({'success': true});
}

/// Dulu menghapus sesi CI4 lain. Dunia JWT stateless: tidak ada yang
/// bisa dihapus dari sisi server (token kedaluwarsa sendiri) → sukses no-op.
Future<Response> _closeSession(Request request) async {
  return jsonOk({'success': true});
}

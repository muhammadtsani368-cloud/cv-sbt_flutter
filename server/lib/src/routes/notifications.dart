import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../app.dart';
import '../auth.dart';
import '../http.dart';

/// Route notifikasi — logika sama dengan `Notifications.php`.
Router notificationRoutes() {
  final r = Router()
    ..get('/api/notifications', withAuth(_index))
    ..post('/api/notifications/read-all', withAuth(_markAllRead))
    ..get('/api/notifications/unread-count', withAuth(_unreadCount))
    ..post('/api/notifications/<id>/read', withAuth1(_markRead));
  return r;
}

Map<String, dynamic> _notifJson(Map<String, dynamic> n) => {
      'id': n['id'],
      'order_id': n['order_id'],
      'notification_type': n['notification_type'],
      'message': n['message'],
      'link': n['link'],
      'status': n['status'],
      'is_read': n['is_read'] == 1 || n['is_read'] == true,
      'sent_at': n['sent_at'],
      'created_at': n['created_at'],
    };

Future<Response> _index(Request request) async {
  final userId = authUserId(request);
  final rows = await App.db.query(
    'SELECT * FROM notifications WHERE recipient_id = ? '
    'ORDER BY created_at DESC',
    [userId],
  );
  final unread = await _countUnread(userId);

  return jsonOk({
    'notifications': [
      for (final r in rows) _notifJson(r.toColumnMap()),
    ],
    'unread_count': unread,
  });
}

Future<Response> _unreadCount(Request request) async {
  final count = await _countUnread(authUserId(request));
  return jsonOk({'count': count});
}

Future<Response> _markRead(Request request, String id) async {
  final notifId = int.tryParse(id);
  if (notifId == null) {
    throw ApiException.badRequest('ID notifikasi tidak valid');
  }
  final userId = authUserId(request);

  final row = await App.db.queryOne(
    'SELECT * FROM notifications WHERE id = ?',
    [notifId],
  );
  if (row == null || row['recipient_id'] != userId) {
    throw ApiException.notFound('Notifikasi tidak ditemukan.');
  }

  await App.db.execute(
    'UPDATE notifications SET is_read = 1 WHERE id = ?',
    [notifId],
  );

  return jsonOk({
    'message': 'Notifikasi ditandai sudah dibaca.',
    'link': row['link'],
  });
}

Future<Response> _markAllRead(Request request) async {
  await App.db.execute(
    'UPDATE notifications SET is_read = 1 WHERE recipient_id = ? '
    'AND is_read = 0',
    [authUserId(request)],
  );
  return jsonOk({'message': 'Semua notifikasi ditandai sudah dibaca.'});
}

Future<int> _countUnread(int userId) async {
  final row = await App.db.queryOne(
    'SELECT COUNT(*) AS n FROM notifications '
    'WHERE recipient_id = ? AND is_read = 0',
    [userId],
  );
  return (row?['n'] as int?) ?? 0;
}

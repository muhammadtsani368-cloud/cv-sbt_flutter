import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../app.dart';
import '../../auth.dart';
import '../../http.dart';
import '../../services/notifications.dart';
import '../../services/orders.dart';
import '../orders.dart' show paymentJson;

/// Verifikasi pembayaran admin — logika sama dengan `Admin/Payments.php`.
Router adminPaymentRoutes() {
  final r = Router()
    ..get('/api/admin/payments', withAdmin(_index))
    ..post('/api/admin/payments/<id>/verify', withAdmin1(_verify));
  return r;
}

Future<Response> _index(Request request) async {
  final rows = await App.db.query(
    'SELECT payments.*, orders.order_number, orders.status AS order_status, '
    'orders.customer_id, users.full_name, users.email '
    'FROM payments '
    'LEFT JOIN orders ON orders.id = payments.order_id '
    'LEFT JOIN users ON users.id = orders.customer_id '
    'ORDER BY payments.created_at DESC',
  );

  return jsonOk({
    'payments': [
      for (final r in rows) paymentJson(r.toColumnMap()),
    ],
  });
}

Future<Response> _verify(Request request, String id) async {
  final paymentId = _parseId(id);
  final body = await readJson(request);
  final action = '${body['action'] ?? ''}';

  if (action != 'verify' && action != 'reject') {
    throw ApiException.badRequest('Aksi tidak valid.');
  }

  final payment = await App.db.queryOne('SELECT * FROM payments WHERE id = ?', [
    paymentId,
  ]);
  if (payment == null) {
    throw ApiException.notFound('Pembayaran tidak ditemukan.');
  }
  final p = payment.toColumnMap();

  final newStatus = action == 'verify' ? 'verified' : 'rejected';
  final orderNewStatus = action == 'verify' ? 'verified' : 'pending';
  final adminId = authUserId(request);

  await App.db.transaction((tx) async {
    await tx.execute(
      'UPDATE payments SET status = ?, verified_by = ?, verified_at = NOW(), '
      'updated_at = NOW() WHERE id = ?',
      [newStatus, adminId, paymentId],
    );
    await tx.execute(
      'UPDATE orders SET status = ?, updated_at = NOW() WHERE id = ?',
      [orderNewStatus, p['order_id']],
    );
    // PHP selalu mencatat old_status 'pending' — dipertahankan.
    await logStatus(
      tx,
      p['order_id'] as int,
      'pending',
      orderNewStatus,
      adminId,
      'Pembayaran ${action == 'verify' ? 'diverifikasi' : 'ditolak'}',
    );
  });

  final order = await App.db.queryOne(
    'SELECT order_number, customer_id FROM orders WHERE id = ?',
    [p['order_id']],
  );
  if (order != null) {
    await Notifications(App.db).notifyPaymentVerified(
      p['order_id'] as int,
      '${order['order_number']}',
      order['customer_id'] as int,
      action == 'verify',
    );
  }

  return jsonOk({
    'message': 'Pembayaran berhasil '
        '${action == 'verify' ? 'diverifikasi.' : 'ditolak.'}',
  });
}

int _parseId(String id) {
  final value = int.tryParse(id);
  if (value == null || value <= 0) {
    throw ApiException.badRequest('ID pembayaran tidak valid');
  }
  return value;
}

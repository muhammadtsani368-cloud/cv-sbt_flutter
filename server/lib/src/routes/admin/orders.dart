import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../app.dart';
import '../../auth.dart';
import '../../http.dart';
import '../../services/notifications.dart';
import '../../services/orders.dart';
import '../orders.dart' show paymentJson;

/// Manajemen pesanan admin — logika sama dengan `Admin/Orders.php`.
Router adminOrderRoutes() {
  final r = Router()
    ..get('/api/admin/orders', withAdmin(_index))
    ..get('/api/admin/orders/export', withAdmin(_export))
    ..get('/api/admin/orders/<id>', withAdmin1(_detail))
    ..post('/api/admin/orders/<id>/status', withAdmin1(_updateStatus))
    ..post('/api/admin/orders/<id>/delete', withAdmin1(_delete))
    ..post('/api/admin/orders/<id>/restore', withAdmin1(_restore))
    ..post('/api/admin/orders/delete-all', withAdmin(_deleteAll))
    ..get('/api/admin/orders/<id>/print-po', withAdmin1(_printPo));
  return r;
}

// ------------------------------------------------------------------ index

Future<Response> _index(Request request) async {
  final status = queryString(request, 'status');
  final customerType = queryString(request, 'customer_type');
  final dateFrom = queryString(request, 'date_from');
  final dateTo = queryString(request, 'date_to');

  final where = <String>['deleted_at IS NULL'];
  final params = <Object?>[];

  if (status != null && status.isNotEmpty) {
    where.add('status = ?');
    params.add(status);
  }
  if (customerType != null && customerType.isNotEmpty) {
    where.add('customer_type = ?');
    params.add(customerType);
  }
  if (dateFrom != null && dateFrom.isNotEmpty) {
    where.add('created_at >= ?');
    params.add(dateFrom);
  }
  if (dateTo != null && dateTo.isNotEmpty) {
    where.add('created_at <= ?');
    params.add('$dateTo 23:59:59');
  }

  final rows = await App.db.query(
    'SELECT * FROM orders WHERE ${where.join(' AND ')} '
    'ORDER BY created_at DESC',
    params,
  );

  return jsonOk({
    'orders': [
      for (final r in rows) orderJson(r.toColumnMap()),
    ],
  });
}

// ----------------------------------------------------------------- detail

Future<Response> _detail(Request request, String id) async {
  final orderId = _parseId(id);

  // withDeleted — pesanan terhapus tetap bisa dilihat (sama dengan PHP).
  final order = await App.db.queryOne('SELECT * FROM orders WHERE id = ?', [
    orderId,
  ]);
  if (order == null) {
    throw ApiException.notFound('Pesanan tidak ditemukan.');
  }

  final o = order.toColumnMap();
  final items = await App.db.query(orderItemsQuery, [orderId]);
  final logs = await App.db.query(
    'SELECT * FROM order_status_logs WHERE order_id = ? '
    'ORDER BY created_at ASC',
    [orderId],
  );
  final payment = await App.db.queryOne(
    'SELECT * FROM payments WHERE order_id = ?',
    [orderId],
  );
  final user = await App.db.queryOne(
    'SELECT id, full_name, email, phone_number, user_type, status '
    'FROM users WHERE id = ?',
    [o['customer_id']],
  );

  Map<String, dynamic>? company;
  if (o['customer_type'] == 'corporate') {
    final c = await App.db.queryOne(
      'SELECT * FROM corporate_customers WHERE user_id = ?',
      [o['customer_id']],
    );
    company = c?.toColumnMap();
  }

  return jsonOk({
    'order': orderJson(o),
    'items': [
      for (final r in items) r.toColumnMap(),
    ],
    'logs': [
      for (final r in logs) r.toColumnMap(),
    ],
    'payment': payment == null ? null : paymentJson(payment.toColumnMap()),
    'customer': user?.toColumnMap(),
    'company': company,
  });
}

// ------------------------------------------------------------- updateStatus

const _allowedTransitions = <String, List<String>>{
  'pending': ['verified', 'cancelled'],
  'verified': ['processing', 'cancelled'],
  'processing': ['ready_to_ship', 'cancelled'],
  'ready_to_ship': ['shipped', 'cancelled'],
  'shipped': ['completed'],
};

Future<Response> _updateStatus(Request request, String id) async {
  final orderId = _parseId(id);
  final body = await readJson(request);
  final newStatus = '${body['status'] ?? ''}'.trim();
  final notes = _emptyToNull(body['notes']);
  final dueDate = _emptyToNull(body['due_date']);

  final order = await App.db.queryOne('SELECT * FROM orders WHERE id = ?', [
    orderId,
  ]);
  if (order == null) {
    throw ApiException.notFound('Pesanan tidak ditemukan.');
  }
  final o = order.toColumnMap();
  final oldStatus = '${o['status']}';

  final allowed = _allowedTransitions[oldStatus];
  if (allowed == null || !allowed.contains(newStatus)) {
    throw ApiException.badRequest('Transisi status tidak valid.');
  }

  if (newStatus == 'verified' && o['customer_type'] == 'corporate') {
    if (dueDate == null) {
      throw ApiException.badRequest(
        'Tanggal jatuh tempo harus diisi untuk pesanan corporate.',
      );
    }
  }

  final adminId = authUserId(request);

  await App.db.transaction((tx) async {
    if (newStatus == 'verified' && o['customer_type'] == 'corporate') {
      await tx.execute(
        'UPDATE orders SET status = ?, due_date = ?, updated_at = NOW() '
        'WHERE id = ?',
        [newStatus, dueDate, orderId],
      );
    } else {
      await tx.execute(
        'UPDATE orders SET status = ?, updated_at = NOW() WHERE id = ?',
        [newStatus, orderId],
      );
    }
    await logStatus(tx, orderId, oldStatus, newStatus, adminId, notes);
  });

  await Notifications(App.db).notifyStatusChanged(
    orderId,
    '${o['order_number']}',
    o['customer_id'] as int,
    oldStatus,
    newStatus,
  );

  return jsonOk({'message': 'Status pesanan berhasil diperbarui.'});
}

// ------------------------------------------------------------------ delete

Future<Response> _delete(Request request, String id) async {
  final orderId = _parseId(id);
  final order = await App.db.queryOne('SELECT * FROM orders WHERE id = ?', [
    orderId,
  ]);
  if (order == null) {
    throw ApiException.notFound('Pesanan tidak ditemukan.');
  }
  if (order['deleted_at'] != null) {
    throw ApiException.badRequest('Pesanan sudah dihapus.');
  }

  await App.db.execute(
    'UPDATE orders SET deleted_at = NOW(), updated_at = NOW() WHERE id = ?',
    [orderId],
  );
  return jsonOk({'message': 'Pesanan berhasil dihapus.'});
}

Future<Response> _restore(Request request, String id) async {
  final orderId = _parseId(id);
  final order = await App.db.queryOne('SELECT * FROM orders WHERE id = ?', [
    orderId,
  ]);
  if (order == null) {
    throw ApiException.notFound('Pesanan tidak ditemukan.');
  }
  if (order['deleted_at'] == null) {
    throw ApiException.badRequest('Pesanan tidak dalam status terhapus.');
  }

  await App.db.execute(
    'UPDATE orders SET deleted_at = NULL, updated_at = NOW() WHERE id = ?',
    [orderId],
  );
  return jsonOk({'message': 'Pesanan berhasil dipulihkan.'});
}

Future<Response> _deleteAll(Request request) async {
  final countRow = await App.db.queryOne(
    'SELECT COUNT(*) AS c FROM orders WHERE deleted_at IS NULL',
  );
  final count = (countRow?['c'] as int?) ?? 0;
  if (count == 0) {
    throw ApiException.badRequest('Tidak ada pesanan yang dapat dihapus.');
  }

  await App.db.execute(
    'UPDATE orders SET deleted_at = NOW() WHERE deleted_at IS NULL',
  );
  return jsonOk({'message': '$count pesanan berhasil dipindahkan ke sampah.'});
}

// ------------------------------------------------------------------ export

Future<Response> _export(Request request) async {
  final rows = await App.db.query(
    'SELECT * FROM orders WHERE deleted_at IS NULL AND status = ? '
    'ORDER BY created_at DESC',
    ['completed'],
  );

  final buf = StringBuffer('\uFEFF'); // BOM UTF-8 (sama dengan PHP)
  buf.writeln(_csvLine([
    'No',
    'No. Pesanan',
    'Pelanggan',
    'Tipe',
    'Total',
    'Status',
    'Tanggal',
  ]));

  var no = 1;
  for (final r in rows) {
    final o = r.toColumnMap();
    final createdAt = o['created_at'];
    final dateStr = createdAt is DateTime
        ? '${createdAt.day.toString().padLeft(2, '0')}/'
            '${createdAt.month.toString().padLeft(2, '0')}/'
            '${createdAt.year} '
            '${createdAt.hour.toString().padLeft(2, '0')}:'
            '${createdAt.minute.toString().padLeft(2, '0')}'
        : '${createdAt ?? ''}';
    buf.writeln(_csvLine([
      '${no++}',
      '${o['order_number']}',
      '${o['customer_id']}', // persis PHP: id pelanggan mentah
      o['customer_type'] == 'individual' ? 'Individu' : 'Perusahaan',
      '${o['total_amount']}',
      orderStatusLabels['${o['status']}'] ?? '${o['status']}',
      dateStr,
    ]));
  }

  final now = DateTime.now();
  final stamp = '${now.year}'
      '${now.month.toString().padLeft(2, '0')}'
      '${now.day.toString().padLeft(2, '0')}';
  return Response.ok(
    buf.toString(),
    headers: {
      'content-type': 'text/csv; charset=utf-8',
      'content-disposition':
          'attachment; filename="laporan-pesanan-$stamp.csv"',
    },
  );
}

/// Format satu baris CSV (kutip ganda digandakan, pemisah koma).
String _csvLine(List<String> fields) {
  return fields.map((f) {
    if (f.contains('"') || f.contains(',') || f.contains('\n')) {
      return '"${f.replaceAll('"', '""')}"';
    }
    return f;
  }).join(',');
}

// ---------------------------------------------------------------- print PO

Future<Response> _printPo(Request request, String id) async {
  final orderId = _parseId(id);
  // PHP: $orderModel->find($id) → ikut filter soft delete.
  final order = await App.db.queryOne(
    'SELECT * FROM orders WHERE id = ? AND deleted_at IS NULL',
    [orderId],
  );
  if (order == null) {
    throw ApiException.notFound('Pesanan tidak ditemukan.');
  }
  final o = order.toColumnMap();

  final items = await App.db.query(orderItemsQuery, [orderId]);
  final po = await App.db.queryOne(
    'SELECT * FROM purchase_orders WHERE order_id = ?',
    [orderId],
  );
  final company = await App.db.queryOne(
    'SELECT * FROM corporate_customers WHERE user_id = ?',
    [o['customer_id']],
  );
  final user = await App.db.queryOne(
    'SELECT full_name, email, phone_number FROM users WHERE id = ?',
    [o['customer_id']],
  );

  return jsonOk({
    'order': orderJson(o),
    'po': po?.toColumnMap(),
    'items': [
      for (final r in items) r.toColumnMap(),
    ],
    'company': company?.toColumnMap(),
    'company_contact': user?.toColumnMap(),
  });
}

// ---------------------------------------------------------------- helpers

int _parseId(String id) {
  final value = int.tryParse(id);
  if (value == null || value <= 0) {
    throw ApiException.badRequest('ID pesanan tidak valid');
  }
  return value;
}

String? _emptyToNull(dynamic v) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? null : s;
}

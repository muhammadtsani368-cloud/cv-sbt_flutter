import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../app.dart';
import '../auth.dart';
import '../http.dart';
import '../services/notifications.dart';
import '../services/orders.dart';
import 'orders.dart' show paymentJson;

/// Route Purchase Order corporate — logika sama dengan `PurchaseOrders.php`.
///
/// Catatan penting (sama dengan PHP): PO **tidak** memotong stok saat
/// dibuat — stok hanya dipotong pada checkout cart (individual).
Router poRoutes() {
  final r = Router()
    ..get('/api/po', withAuth(_index, roles: ['corporate']))
    ..post('/api/po', withAuth(_store, roles: ['corporate']))
    ..get('/api/po/<id>', withAuth1(_detail, roles: ['corporate']))
    ..post('/api/po/<id>', withAuth1(_update, roles: ['corporate']))
    ..post('/api/po/<id>/cancel', withAuth1(_cancel, roles: ['corporate']))
    ..post('/api/po/<id>/repeat', withAuth1(_repeat, roles: ['corporate']))
    ..get('/api/po/<id>/print', withAuth1(_print, roles: ['corporate']));
  return r;
}

Map<String, dynamic>? poJson(Map<String, dynamic>? p) =>
    p == null ? null : {
          'id': p['id'],
          'order_id': p['order_id'],
          'po_number': p['po_number'],
          'po_document_url': p['po_document_url'],
          'submitted_at': p['submitted_at'],
          'status': p['status'],
          'created_at': p['created_at'],
          'updated_at': p['updated_at'],
        };

/// Format nomor PO sama dengan PHP: `PO/YYYYMMDD/XXXXXX`.
String _generatePoNumber() {
  final now = DateTime.now();
  final y = now.year.toString().padLeft(4, '0');
  final m = now.month.toString().padLeft(2, '0');
  final d = now.day.toString().padLeft(2, '0');
  final suffix = randomHexToken(3).toUpperCase();
  return 'PO/$y$m$d/$suffix';
}

Future<Map<String, dynamic>?> _poOf(int orderId) async {
  final row = await App.db.queryOne(
    'SELECT * FROM purchase_orders WHERE order_id = ?',
    [orderId],
  );
  return row?.toColumnMap();
}

/// Pesanan PO milik user login (atau 404).
Future<Map<String, dynamic>> _ownPoOrder(int orderId, int userId) async {
  final row = await App.db.queryOne(
    'SELECT * FROM orders WHERE id = ? AND deleted_at IS NULL',
    [orderId],
  );
  if (row == null ||
      row['customer_id'] != userId ||
      row['customer_type'] != 'corporate') {
    throw ApiException.notFound('Purchase Order tidak ditemukan.');
  }
  return row.toColumnMap();
}

// ------------------------------------------------------------------ index

Future<Response> _index(Request request) async {
  final orders = await App.db.query(
    "SELECT * FROM orders WHERE customer_id = ? AND customer_type = 'corporate' "
    'ORDER BY created_at DESC',
    [authUserId(request)],
  );

  final result = <Map<String, dynamic>>[];
  for (final o in orders) {
    final order = o.toColumnMap();
    final orderId = order['id'] as int;
    final items = await App.db.query(orderItemsQuery, [orderId]);
    result.add({
      'order': orderJson(order),
      'po': poJson(await _poOf(orderId)),
      'items': [
        for (final r in items) r.toColumnMap(),
      ],
    });
  }
  return jsonOk({'pos': result});
}

// ------------------------------------------------------------------ store

Future<Response> _store(Request request) async {
  final body = await readJson(request);
  final items = _parseItems(body, skipInvalid: true);
  final shipping = '${body['shipping_address'] ?? ''}'.trim();
  if (shipping.isEmpty) {
    throw ApiException.badRequest('Alamat pengiriman wajib diisi');
  }
  if (items.isEmpty) {
    throw ApiException.badRequest('Minimal satu produk harus dipilih.');
  }

  final userId = authUserId(request);
  final orderNumber = generateOrderNumber();
  final poNumber = _generatePoNumber();

  final orderId = await App.db.transaction((tx) async {
    // Validasi produk (tanpa cek stok — sama dengan PHP).
    var total = 0;
    final prepared = <List<Object?>>[];
    for (final item in items) {
      final p = await tx.queryOne(
        'SELECT unit_price FROM products WHERE id = ? AND is_active = 1',
        [item.$1],
      );
      if (p == null) {
        throw ApiException.badRequest('Produk tidak valid.');
      }
      final unitPrice = p['unit_price'] as int;
      final subtotal = unitPrice * item.$2;
      total += subtotal;
      prepared.add([item.$1, item.$2, unitPrice, subtotal]);
    }

    final newOrderId = await tx.execute(
      'INSERT INTO orders (order_number, customer_id, customer_type, '
      'total_amount, status, shipping_address, notes, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, NOW(), NOW())',
      [
        orderNumber,
        userId,
        'corporate',
        total,
        'pending',
        shipping,
        _emptyToNull(body['notes']),
      ],
    );

    for (final oi in prepared) {
      await tx.execute(
        'INSERT INTO order_items (order_id, product_id, quantity, '
        'unit_price, subtotal) VALUES (?, ?, ?, ?, ?)',
        [newOrderId, ...oi],
      );
    }

    await tx.execute(
      'INSERT INTO purchase_orders (order_id, po_number, submitted_at, '
      'status, created_at, updated_at) '
      "VALUES (?, ?, NOW(), 'submitted', NOW(), NOW())",
      [newOrderId, poNumber],
    );

    await logStatus(tx, newOrderId, null, 'pending', userId,
        'Purchase Order dibuat');
    await Notifications(tx).notifyOrderCreated(
        newOrderId, orderNumber, userId, 'corporate');

    return newOrderId;
  });

  return jsonOk({
    'message': 'Purchase Order berhasil dikirim.',
    'order_id': orderId,
    'order_number': orderNumber,
    'po_number': poNumber,
  }, status: 201);
}

// ----------------------------------------------------------------- detail

Future<Response> _detail(Request request, String id) async {
  final orderId = _parseId(id);
  final order = await _ownPoOrder(orderId, authUserId(request));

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

  return jsonOk({
    'order': orderJson(order),
    'po': poJson(await _poOf(orderId)),
    'items': [
      for (final r in items) r.toColumnMap(),
    ],
    'logs': [
      for (final r in logs) r.toColumnMap(),
    ],
    'payment': payment == null ? null : paymentJson(payment.toColumnMap()),
  });
}

// ----------------------------------------------------------------- update

Future<Response> _update(Request request, String id) async {
  final orderId = _parseId(id);
  final userId = authUserId(request);
  final order = await _ownPoOrder(orderId, userId);

  if (order['status'] != 'pending') {
    throw ApiException
        .badRequest('Purchase Order tidak dapat diedit karena sudah diproses.');
  }

  final body = await readJson(request);
  final items = _parseItems(body, skipInvalid: true);
  final shipping = '${body['shipping_address'] ?? ''}'.trim();
  if (shipping.isEmpty) {
    throw ApiException.badRequest('Alamat pengiriman wajib diisi');
  }
  if (items.isEmpty) {
    throw ApiException.badRequest('Minimal satu produk harus dipilih.');
  }

  await App.db.transaction((tx) async {
    var total = 0;
    final prepared = <List<Object?>>[];
    for (final item in items) {
      final p = await tx.queryOne(
        'SELECT unit_price FROM products WHERE id = ? AND is_active = 1',
        [item.$1],
      );
      if (p == null) {
        throw ApiException.badRequest('Produk tidak valid.');
      }
      final unitPrice = p['unit_price'] as int;
      final subtotal = unitPrice * item.$2;
      total += subtotal;
      prepared.add([item.$1, item.$2, unitPrice, subtotal]);
    }

    await tx.execute(
      'UPDATE orders SET total_amount = ?, shipping_address = ?, notes = ?, '
      'updated_at = NOW() WHERE id = ?',
      [total, shipping, _emptyToNull(body['notes']), orderId],
    );
    await tx.execute('DELETE FROM order_items WHERE order_id = ?', [orderId]);
    for (final oi in prepared) {
      await tx.execute(
        'INSERT INTO order_items (order_id, product_id, quantity, '
        'unit_price, subtotal) VALUES (?, ?, ?, ?, ?)',
        [orderId, ...oi],
      );
    }

    await logStatus(tx, orderId, '${order['status']}', '${order['status']}',
        userId, 'Purchase Order diperbarui');
  });

  return jsonOk({'message': 'Purchase Order berhasil diperbarui.'});
}

// ----------------------------------------------------------------- cancel

Future<Response> _cancel(Request request, String id) async {
  final orderId = _parseId(id);
  final userId = authUserId(request);
  final order = await _ownPoOrder(orderId, userId);

  if (order['status'] != 'pending') {
    throw ApiException.badRequest('Purchase Order tidak dapat dibatalkan.');
  }

  await App.db.transaction((tx) async {
    await tx.execute(
      "UPDATE orders SET status = 'cancelled', updated_at = NOW() WHERE id = ?",
      [orderId],
    );
    // PO ikut ditandai rejected (sama dengan PHP).
    await tx.execute(
      "UPDATE purchase_orders SET status = 'rejected', updated_at = NOW() "
      'WHERE order_id = ?',
      [orderId],
    );
    await logStatus(tx, orderId, 'pending', 'cancelled', userId,
        'Purchase Order dibatalkan oleh customer');
    await Notifications(tx).notifyOrderCancelled(
      orderId,
      '${order['order_number']}',
      userId,
      '${order['customer_type']}',
    );
  });

  return jsonOk({'message': 'Purchase Order berhasil dibatalkan.'});
}

// ----------------------------------------------------------------- repeat

Future<Response> _repeat(Request request, String id) async {
  final orderId = _parseId(id);
  final userId = authUserId(request);
  final order = await _ownPoOrder(orderId, userId);

  if (order['status'] != 'completed') {
    throw ApiException.badRequest('Hanya PO selesai yang dapat diulang.');
  }

  final oldItems = await App.db.query(
    'SELECT order_items.product_id, order_items.quantity, products.is_active, '
    'products.unit_price FROM order_items '
    'LEFT JOIN products ON products.id = order_items.product_id '
    'WHERE order_items.order_id = ?',
    [orderId],
  );

  final po = await _poOf(orderId);
  final oldPoNumber = po?['po_number'] ?? order['order_number'];

  var total = 0;
  final prepared = <List<Object?>>[];
  for (final r in oldItems) {
    if (r['is_active'] != 1) continue;
    final unitPrice = r['unit_price'] as int;
    final quantity = r['quantity'] as int;
    final subtotal = unitPrice * quantity;
    total += subtotal;
    prepared.add([r['product_id'], quantity, unitPrice, subtotal]);
  }
  if (prepared.isEmpty) {
    throw ApiException.badRequest(
        'Tidak ada produk yang dapat diulang (mungkin sudah tidak aktif).');
  }

  final orderNumber = generateOrderNumber();
  final poNumber = _generatePoNumber();

  final newOrderId = await App.db.transaction((tx) async {
    final newId = await tx.execute(
      'INSERT INTO orders (order_number, customer_id, customer_type, '
      'total_amount, status, shipping_address, notes, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, NOW(), NOW())',
      [
        orderNumber,
        userId,
        'corporate',
        total,
        'pending',
        order['shipping_address'],
        'Repeat dari PO #$oldPoNumber',
      ],
    );
    for (final oi in prepared) {
      await tx.execute(
        'INSERT INTO order_items (order_id, product_id, quantity, '
        'unit_price, subtotal) VALUES (?, ?, ?, ?, ?)',
        [newId, ...oi],
      );
    }
    await tx.execute(
      'INSERT INTO purchase_orders (order_id, po_number, submitted_at, '
      'status, created_at, updated_at) '
      "VALUES (?, ?, NOW(), 'submitted', NOW(), NOW())",
      [newId, poNumber],
    );
    await logStatus(
        tx, newId, null, 'pending', userId,
        'Purchase Order hasil repeat dari PO #${order['order_number']}');
    return newId;
  });

  return jsonOk({
    'message':
        'Purchase Order baru berhasil dibuat berdasarkan PO sebelumnya.',
    'order_id': newOrderId,
    'order_number': orderNumber,
    'po_number': poNumber,
  }, status: 201);
}

// ------------------------------------------------------------------ print

Future<Response> _print(Request request, String id) async {
  final orderId = _parseId(id);
  final order = await _ownPoOrder(orderId, authUserId(request));

  final items = await App.db.query(orderItemsQuery, [orderId]);
  final po = await _poOf(orderId);
  final company = await App.db.queryOne(
    'SELECT * FROM corporate_customers WHERE user_id = ?',
    [order['customer_id']],
  );
  final user = await App.db.queryOne(
    'SELECT full_name, email, phone_number FROM users WHERE id = ?',
    [order['customer_id']],
  );

  return jsonOk({
    'order': orderJson(order),
    'po': poJson(po),
    'items': [
      for (final r in items) r.toColumnMap(),
    ],
    'company': company?.toColumnMap(),
    'company_contact': user?.toColumnMap(),
  });
}

// --------------------------------------------------------------- helpers

/// Parse `items: [{product_id, quantity}]` → list (productId, quantity).
///
/// [skipInvalid] = true meniru PHP (item kosong dilewati), false = error.
List<(int, int)> _parseItems(Map<String, dynamic> body,
    {required bool skipInvalid}) {
  final raw = body['items'];
  if (raw is! List || raw.isEmpty) {
    if (skipInvalid) return const [];
    throw ApiException.badRequest('Minimal satu produk harus dipilih.');
  }
  final result = <(int, int)>[];
  for (final item in raw) {
    if (item is! Map) {
      if (skipInvalid) continue;
      throw ApiException.badRequest('Item tidak valid');
    }
    final productId = int.tryParse('${item['product_id'] ?? ''}');
    final quantity = int.tryParse('${item['quantity'] ?? ''}') ?? 0;
    if (productId == null || productId <= 0 || quantity <= 0) {
      if (skipInvalid) continue;
      throw ApiException.badRequest('Item tidak valid');
    }
    result.add((productId, quantity));
  }
  return result;
}

int _parseId(String id) {
  final value = int.tryParse(id);
  if (value == null || value <= 0) {
    throw ApiException.badRequest('ID Purchase Order tidak valid');
  }
  return value;
}

String? _emptyToNull(dynamic v) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? null : s;
}

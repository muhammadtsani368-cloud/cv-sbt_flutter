import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../app.dart';
import '../auth.dart';
import '../http.dart';
import '../services/notifications.dart';
import '../services/orders.dart';

/// Route pesanan pelanggan — logika sama dengan `Orders.php` + `Cart.php`.
///
/// Catatan: keranjang (cart) dipegang di sisi client (Flutter), jadi
/// `POST /api/orders` adalah pengganti `Cart::placeOrder`.
Router orderRoutes() {
  final r = Router()
    ..get('/api/orders',
        withAuth(_index, roles: ['individual', 'corporate']))
    ..post('/api/orders', withAuth(_placeOrder, roles: ['individual']))
    ..get('/api/orders/<id>',
        withAuth1(_detail, roles: ['individual', 'corporate']))
    ..post('/api/orders/<id>/payment',
        withAuth1(_submitPayment, roles: ['individual', 'corporate']))
    ..post('/api/orders/<id>/cancel',
        withAuth1(_cancel, roles: ['individual', 'corporate']))
    ..get('/api/orders/<id>/invoice',
        withAuth1(_invoice, roles: ['individual', 'corporate']))
    ..post('/api/orders/<id>/repeat',
        withAuth1(_repeat, roles: ['individual', 'corporate']));
  return r;
}

Map<String, dynamic> paymentJson(Map<String, dynamic> p) => {
      'id': p['id'],
      'order_id': p['order_id'],
      'payment_method': p['payment_method'],
      'amount_paid': p['amount_paid'],
      'payment_proof_url': p['payment_proof_url'],
      'status': p['status'],
      'verified_by': p['verified_by'],
      'verified_at': p['verified_at'],
      'created_at': p['created_at'],
      'updated_at': p['updated_at'],
    };

/// Ambil pesanan milik user yang sedang login (atau lempar 404).
Future<Map<String, dynamic>> _ownOrder(int id, int userId) async {
  final row = await App.db.queryOne(
    'SELECT * FROM orders WHERE id = ? AND deleted_at IS NULL',
    [id],
  );
  if (row == null || row['customer_id'] != userId) {
    throw ApiException.notFound('Pesanan tidak ditemukan.');
  }
  return row.toColumnMap();
}

// ------------------------------------------------------------------ index

Future<Response> _index(Request request) async {
  final rows = await App.db.query(
    'SELECT * FROM orders WHERE customer_id = ? AND deleted_at IS NULL '
    'ORDER BY created_at DESC',
    [authUserId(request)],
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
  final order = await _ownOrder(orderId, authUserId(request));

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
    'items': [
      for (final r in items) r.toColumnMap(),
    ],
    'logs': [
      for (final r in logs) r.toColumnMap(),
    ],
    'payment': payment == null ? null : paymentJson(payment.toColumnMap()),
  });
}

// ------------------------------------------------------------- place order

Future<Response> _placeOrder(Request request) async {
  final body = await readJson(request);
  final shipping = '${body['shipping_address'] ?? ''}'.trim();
  final notes = _emptyToNull(body['notes']);

  if (shipping.isEmpty) {
    throw ApiException.badRequest('Alamat pengiriman wajib diisi');
  }

  final rawItems = body['items'];
  if (rawItems is! List || rawItems.isEmpty) {
    throw ApiException.badRequest('Keranjang belanja kosong');
  }

  // Gabung item per produk (urut id produk → kunci baris konsisten,
  // mencegah deadlock saat transaksi bersamaan).
  final merged = <int, int>{};
  for (final raw in rawItems) {
    if (raw is! Map) {
      throw ApiException.badRequest('Item keranjang tidak valid');
    }
    final productId = int.tryParse('${raw['product_id'] ?? ''}');
    final quantity = int.tryParse('${raw['quantity'] ?? ''}') ?? 0;
    if (productId == null || productId <= 0 || quantity <= 0) {
      throw ApiException.badRequest('Item keranjang tidak valid');
    }
    merged[productId] = (merged[productId] ?? 0) + quantity;
  }
  final productIds = merged.keys.toList()..sort();

  final userId = authUserId(request);
  final orderNumber = generateOrderNumber();

  final orderId = await App.db.transaction((tx) async {
    var total = 0;
    final prepared = <List<Object?>>[];

    for (final productId in productIds) {
      final quantity = merged[productId]!;
      final p = await tx.queryOne(
        'SELECT * FROM products WHERE id = ? FOR UPDATE',
        [productId],
      );
      if (p == null || p['is_active'] != 1) {
        throw ApiException.badRequest('Produk di keranjang sudah tidak tersedia');
      }
      final productName = '${p['product_name']}';
      final unitPrice = p['unit_price'] as int;

      // Decrement terjaga — gagal jika stok kurang (lebih aman dari PHP).
      final affected = await tx.execute(
        'UPDATE products SET stock_quantity = stock_quantity - ? '
        'WHERE id = ? AND stock_quantity >= ?',
        [quantity, productId, quantity],
      );
      if (affected == 0) {
        throw ApiException.badRequest('Stok $productName tidak mencukupi');
      }

      final subtotal = unitPrice * quantity;
      total += subtotal;
      prepared.add([productId, quantity, unitPrice, subtotal]);
    }

    final newOrderId = await tx.execute(
      'INSERT INTO orders (order_number, customer_id, customer_type, '
      'total_amount, status, shipping_address, notes, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, NOW(), NOW())',
      [orderNumber, userId, 'individual', total, 'pending', shipping, notes],
    );

    for (final item in prepared) {
      await tx.execute(
        'INSERT INTO order_items (order_id, product_id, quantity, '
        'unit_price, subtotal) VALUES (?, ?, ?, ?, ?)',
        [newOrderId, ...item],
      );
    }

    await logStatus(tx, newOrderId, null, 'pending', userId, 'Pesanan dibuat');
    await Notifications(tx)
        .notifyOrderCreated(newOrderId, orderNumber, userId, 'individual');

    return newOrderId;
  });

  return jsonOk({
    'message': 'Pesanan berhasil dibuat.',
    'order_id': orderId,
    'order_number': orderNumber,
  }, status: 201);
}

// ----------------------------------------------------------------- payment

Future<Response> _submitPayment(Request request, String id) async {
  final orderId = _parseId(id);
  final userId = authUserId(request);
  final order = await _ownOrder(orderId, userId);

  final existing = await App.db.queryOne(
    'SELECT id FROM payments WHERE order_id = ?',
    [orderId],
  );
  if (existing != null) {
    throw ApiException.conflict('Pembayaran sudah pernah diupload.');
  }

  // Aturan status sama dengan PHP.
  if (order['customer_type'] == 'individual' && order['status'] != 'pending') {
    throw ApiException.badRequest('Pesanan tidak dapat dibayar.');
  }
  if (order['customer_type'] == 'corporate') {
    if (order['status'] != 'verified') {
      throw ApiException
          .badRequest('Pesanan belum diverifikasi, belum dapat dibayar.');
    }
    if (order['due_date'] == null) {
      throw ApiException.badRequest('Tanggal jatuh tempo belum ditentukan.');
    }
  }

  final body = await readJson(request);
  final amount = int.tryParse('${body['amount_paid'] ?? ''}') ?? 0;
  if (amount <= 0) {
    throw ApiException.badRequest('Nominal pembayaran harus lebih dari 0');
  }
  final method = '${body['payment_method'] ?? ''}';
  if (method != 'bank_transfer') {
    throw ApiException
        .badRequest('Metode pembayaran hanya mendukung bank_transfer');
  }

  final fileName = '${body['file_name'] ?? ''}';
  var base64Data = '${body['file_base64'] ?? ''}';
  const prefix = 'data:';
  if (base64Data.startsWith(prefix)) {
    final comma = base64Data.indexOf(',');
    if (comma > 0) base64Data = base64Data.substring(comma + 1);
  }
  List<int> bytes;
  try {
    bytes = base64Decode(base64Data);
  } catch (_) {
    throw ApiException.badRequest('File bukti pembayaran tidak valid');
  }

  final proofUrl = await _saveUpload('payments', fileName, bytes);

  await App.db.execute(
    'INSERT INTO payments (order_id, payment_method, amount_paid, '
    'payment_proof_url, status, created_at, updated_at) '
    "VALUES (?, ?, ?, ?, 'pending', NOW(), NOW())",
    [orderId, method, amount, proofUrl],
  );

  await logStatus(
    App.db,
    orderId,
    '${order['status']}',
    '${order['status']}',
    userId,
    'Pembayaran diupload, menunggu verifikasi admin',
  );
  await Notifications(App.db).notifyPaymentUploaded(
    orderId,
    '${order['order_number']}',
    order['customer_id'] as int,
  );

  return jsonOk({
    'message':
        'Bukti pembayaran berhasil diupload. Menunggu verifikasi admin.',
    'payment_proof_url': proofUrl,
  });
}

// ------------------------------------------------------------------ cancel

Future<Response> _cancel(Request request, String id) async {
  final orderId = _parseId(id);
  final userId = authUserId(request);
  final order = await _ownOrder(orderId, userId);

  if (order['status'] != 'pending') {
    throw ApiException.badRequest('Pesanan tidak dapat dibatalkan.');
  }

  await App.db.execute(
    "UPDATE orders SET status = 'cancelled', updated_at = NOW() WHERE id = ?",
    [orderId],
  );
  await logStatus(App.db, orderId, 'pending', 'cancelled', userId,
      'Pesanan dibatalkan oleh customer');
  await Notifications(App.db).notifyOrderCancelled(
    orderId,
    '${order['order_number']}',
    userId,
    '${order['customer_type']}',
  );

  return jsonOk({'message': 'Pesanan berhasil dibatalkan.'});
}

// ----------------------------------------------------------------- invoice

Future<Response> _invoice(Request request, String id) async {
  final orderId = _parseId(id);
  final order = await _ownOrder(orderId, authUserId(request));

  if (order['status'] != 'completed') {
    throw ApiException.badRequest('Invoice hanya tersedia untuk pesanan selesai.');
  }

  final items = await App.db.query(orderItemsQuery, [orderId]);
  final payment = await App.db.queryOne(
    'SELECT * FROM payments WHERE order_id = ?',
    [orderId],
  );
  final user = await App.db.queryOne(
    'SELECT full_name FROM users WHERE id = ?',
    [order['customer_id']],
  );

  final customerType = '${order['customer_type']}';
  final customerTable = customerType == 'individual'
      ? 'individual_customers'
      : 'corporate_customers';
  final customer = await App.db.queryOne(
    'SELECT * FROM $customerTable WHERE user_id = ?',
    [order['customer_id']],
  );

  final profile = customer?.toColumnMap() ?? <String, dynamic>{};
  profile['nama_lengkap'] = user?['full_name'];

  return jsonOk({
    'order': orderJson(order),
    'items': [
      for (final r in items) r.toColumnMap(),
    ],
    'payment': payment == null ? null : paymentJson(payment.toColumnMap()),
    'customer': profile,
  });
}

// ------------------------------------------------------------------ repeat

Future<Response> _repeat(Request request, String id) async {
  final orderId = _parseId(id);
  final order = await _ownOrder(orderId, authUserId(request));

  if (order['status'] != 'completed') {
    throw ApiException.badRequest('Hanya pesanan selesai yang dapat diulang.');
  }

  final rows = await App.db.query(
    'SELECT order_items.product_id, order_items.quantity, '
    'products.is_active, products.product_name '
    'FROM order_items LEFT JOIN products ON products.id = order_items.product_id '
    'WHERE order_items.order_id = ?',
    [orderId],
  );

  final result = <Map<String, dynamic>>[];
  for (final r in rows) {
    if (r['is_active'] != 1) continue;
    result.add({
      'product_id': r['product_id'],
      'quantity': r['quantity'],
      'product_name': r['product_name'],
    });
  }

  if (result.isEmpty) {
    throw ApiException.badRequest(
        'Tidak ada produk yang dapat diulang (mungkin sudah tidak aktif).');
  }

  return jsonOk({
    'message':
        '${result.length} produk dari pesanan #${order['order_number']} '
        'berhasil ditambahkan ke keranjang.',
    'items': result,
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

const _allowedUploadExt = {'jpg', 'jpeg', 'png', 'pdf'};

/// Simpan upload (base64 sudah di-decode) ke `<uploadsDir>/<subdir>/`
/// dan kembalikan URL publik yang disajikan oleh static handler.
Future<String> _saveUpload(
  String subdir,
  String originalName,
  List<int> bytes, {
  int maxBytes = 2048 * 1024,
}) async {
  if (bytes.isEmpty) {
    throw ApiException.badRequest('File bukti pembayaran tidak valid.');
  }
  if (bytes.length > maxBytes) {
    throw ApiException.badRequest('Ukuran file maksimal 2 MB');
  }
  final dot = originalName.lastIndexOf('.');
  final ext = dot > 0 ? originalName.substring(dot + 1).toLowerCase() : '';
  if (!_allowedUploadExt.contains(ext)) {
    throw ApiException.badRequest('Format file harus jpg, jpeg, png, atau pdf');
  }

  final dir = Directory('${App.config.uploadsDir}/$subdir');
  await dir.create(recursive: true);
  final newName = '${_randomName()}.$ext';
  await File('${dir.path}/$newName').writeAsBytes(bytes, flush: true);
  return '/writable/uploads/$subdir/$newName';
}

String _randomName() {
  final now = DateTime.now();
  final stamp = now.millisecondsSinceEpoch.toRadixString(36);
  final rand = randomHexToken(6);
  return '${stamp}_$rand';
}

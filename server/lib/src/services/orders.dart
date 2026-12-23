import '../auth.dart';
import '../db.dart';

/// Format nomor order sama dengan PHP: `INV/YYYYMMDD/XXXXXX`
/// (6 karakter acak — pengganti `substr(uniqid(), -6)`).
String generateOrderNumber() {
  final now = DateTime.now();
  final y = now.year.toString().padLeft(4, '0');
  final m = now.month.toString().padLeft(2, '0');
  final d = now.day.toString().padLeft(2, '0');
  final suffix = randomHexToken(3).toUpperCase();
  return 'INV/$y$m$d/$suffix';
}

/// Catat perubahan status ke `order_status_logs` (sama dengan `log()` CI4).
Future<void> logStatus(
  Db db,
  int orderId,
  String? oldStatus,
  String newStatus,
  int? changedBy,
  String? notes,
) async {
  await db.execute(
    'INSERT INTO order_status_logs '
    '(order_id, old_status, new_status, changed_by, notes, created_at) '
    'VALUES (?, ?, ?, ?, ?, NOW())',
    [orderId, oldStatus, newStatus, changedBy, notes],
  );
}

/// Serialisasi baris `orders` → JSON.
Map<String, dynamic> orderJson(Map<String, dynamic> o) => {
      'id': o['id'],
      'order_number': o['order_number'],
      'customer_id': o['customer_id'],
      'customer_type': o['customer_type'],
      'total_amount': o['total_amount'],
      'status': o['status'],
      'shipping_address': o['shipping_address'],
      'notes': o['notes'],
      'due_date': o['due_date']?.toString(),
      'deleted_at': o['deleted_at']?.toString(),
      'created_at': o['created_at'],
      'updated_at': o['updated_at'],
    };

/// Label status (dipakai beberapa endpoint).
const orderStatusLabels = <String, String>{
  'pending': 'Menunggu Verifikasi',
  'verified': 'Terverifikasi',
  'processing': 'Diproses',
  'ready_to_ship': 'Siap Dikirim',
  'shipped': 'Dikirim',
  'completed': 'Selesai',
  'cancelled': 'Dibatalkan',
};

/// Query item pesanan — menyertakan nama & kode produk (join).
const orderItemsQuery = 'SELECT order_items.*, products.product_name, '
    'products.product_code, products.image_url '
    'FROM order_items LEFT JOIN products ON products.id = order_items.product_id '
    'WHERE order_items.order_id = ? ORDER BY order_items.id ASC';

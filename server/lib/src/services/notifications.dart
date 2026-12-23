import '../db.dart';

/// Port dari `App\Libraries\NotificationService` (CI4).
///
/// Semua pesan & link disamakan dengan versi PHP supaya pengalaman user
/// tidak berubah.
class Notifications {
  final Db db;

  Notifications(this.db);

  Future<void> notifyOrderCreated(
    int orderId,
    String orderNumber,
    int customerId,
    String customerType,
  ) async {
    final customer = await db.queryOne(
      'SELECT full_name FROM users WHERE id = ?',
      [customerId],
    );
    if (customer == null) return;

    final adminId = await _adminId();
    final name = customer['full_name'];
    final typeLabel = customerType == 'corporate' ? 'Corporate' : 'Individual';

    if (adminId != null) {
      await _create(
        adminId,
        orderId,
        'order_created',
        'Pesanan baru #$orderNumber dari $name ($typeLabel)',
        '/admin/orders/$orderId',
      );
    }
    await _create(
      customerId,
      orderId,
      'order_created',
      'Pesanan #$orderNumber berhasil dibuat',
      '/orders/$orderId',
    );
  }

  Future<void> notifyStatusChanged(
    int orderId,
    String orderNumber,
    int customerId,
    String oldStatus,
    String newStatus,
  ) async {
    await _create(
      customerId,
      orderId,
      'status_updated',
      'Pesanan #$orderNumber status berubah: '
      '${statusLabel(oldStatus)} → ${statusLabel(newStatus)}',
      '/orders/$orderId',
    );
  }

  Future<void> notifyPaymentVerified(
    int orderId,
    String orderNumber,
    int customerId,
    bool verified,
  ) async {
    final message = verified
        ? 'Pembayaran pesanan #$orderNumber telah diverifikasi'
        : 'Pembayaran pesanan #$orderNumber ditolak';
    await _create(
      customerId,
      orderId,
      'payment_verified',
      message,
      '/orders/$orderId',
    );
  }

  Future<void> notifyPaymentUploaded(
    int orderId,
    String orderNumber,
    int customerId,
  ) async {
    final customer = await db.queryOne(
      'SELECT full_name FROM users WHERE id = ?',
      [customerId],
    );
    if (customer == null) return;

    final adminId = await _adminId();
    if (adminId != null) {
      await _create(
        adminId,
        orderId,
        'payment_verified',
        'Pembayaran baru diupload untuk pesanan #$orderNumber '
        'oleh ${customer['full_name']}',
        '/admin/orders/$orderId',
      );
    }
  }

  Future<void> notifyOrderCancelled(
    int orderId,
    String orderNumber,
    int customerId,
    String customerType,
  ) async {
    final customer = await db.queryOne(
      'SELECT full_name FROM users WHERE id = ?',
      [customerId],
    );
    if (customer == null) return;

    final adminId = await _adminId();
    final typeLabel = customerType == 'corporate' ? 'Corporate' : 'Individual';
    if (adminId != null) {
      await _create(
        adminId,
        orderId,
        'status_updated',
        'Pesanan #$orderNumber dibatalkan oleh '
        '${customer['full_name']} ($typeLabel)',
        '/admin/orders/$orderId',
      );
    }
    await _create(
      customerId,
      orderId,
      'status_updated',
      'Pesanan #$orderNumber telah dibatalkan',
      '/orders/$orderId',
    );
  }

  Future<void> _create(
    int recipientId,
    int? orderId,
    String type,
    String message,
    String? link,
  ) async {
    await db.execute(
      'INSERT INTO notifications '
      '(recipient_id, order_id, notification_type, message, link, status, '
      'is_read, sent_at, created_at) '
      'VALUES (?, ?, ?, ?, ?, \'sent\', 0, NOW(), NOW())',
      [recipientId, orderId, type, message, link],
    );
  }

  Future<int?> _adminId() async {
    final admin = await db.queryOne(
      "SELECT id FROM users WHERE user_type = 'admin' ORDER BY id ASC",
    );
    return admin == null ? null : admin['id'] as int;
  }

  static String statusLabel(String status) {
    const labels = {
      'pending': 'Menunggu Verifikasi',
      'verified': 'Terverifikasi',
      'processing': 'Diproses',
      'ready_to_ship': 'Siap Dikirim',
      'shipped': 'Dikirim',
      'completed': 'Selesai',
      'cancelled': 'Dibatalkan',
    };
    return labels[status] ?? status;
  }
}

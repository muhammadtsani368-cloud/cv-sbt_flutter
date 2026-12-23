import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import 'shell.dart';

/// Daftar notifikasi pelanggan (`GET /api/notifications`).
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  List<dynamic> _notifications = [];
  int _unread = 0;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('/api/notifications');
      if (!mounted) return;
      setState(() {
        _notifications = res['notifications'] as List<dynamic>? ?? [];
        _unread = (res['unread_count'] as num?)?.toInt() ?? 0;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showApiError(context, e);
      }
    }
  }

  Future<void> _markAllRead() async {
    setState(() => _busy = true);
    try {
      final res = await api.post('/api/notifications/read-all');
      if (!mounted) return;
      showSuccess(context, '${res['message'] ?? 'Semua notifikasi sudah dibaca.'}');
      await _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Tandai dibaca; bila ada link internal → langsung buka.
  Future<void> _open(Map<String, dynamic> n) async {
    try {
      final res = await api.post('/api/notifications/${n['id']}/read');
      if (!mounted) return;
      final link = res['link'];
      if (link != null && '$link'.startsWith('/')) {
        context.go('$link');
      } else {
        await _load();
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  IconData _iconFor(String type) {
    if (type.contains('payment')) return Icons.payments_outlined;
    if (type.contains('cancel')) return Icons.cancel_outlined;
    if (type.contains('order') || type.contains('status')) {
      return Icons.receipt_long_outlined;
    }
    return Icons.notifications_outlined;
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Notifikasi',
      current: 'notifications',
      child: _loading
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: ContentWidth(child: _body()),
              ),
            ),
    );
  }

  Widget _body() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // --- Ringkasan + aksi ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _unread > 0
                        ? '$_unread notifikasi belum dibaca'
                        : 'Semua notifikasi sudah dibaca',
                    style: TextStyle(
                        color: Colors.blueGrey.shade700,
                        fontWeight: FontWeight.w500),
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed:
                      _busy || _unread == 0 ? null : _markAllRead,
                  icon: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.done_all, size: 18),
                  label: const Text('Tandai semua sudah dibaca',
                      style: TextStyle(fontSize: 13)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        if (_notifications.isEmpty)
          emptyState(Icons.notifications_none_outlined,
              'Belum ada notifikasi untuk Anda.')
        else
          for (final raw in _notifications)
            _item(raw as Map<String, dynamic>),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _item(Map<String, dynamic> n) {
    final unread = n['is_read'] == false;
    final type = '${n['notification_type'] ?? ''}';

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: unread ? const Color(0xFFE3F2FD) : Colors.white,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _open(n),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: (unread ? kPrimary : Colors.blueGrey)
                    .withValues(alpha: 0.12),
                child: Icon(
                  _iconFor(type),
                  size: 19,
                  color: unread ? kPrimary : Colors.blueGrey.shade600,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${n['message'] ?? '-'}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight:
                            unread ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(formatWaktu(n['created_at']),
                            style: TextStyle(
                                fontSize: 12,
                                color: Colors.blueGrey.shade500)),
                        if (unread) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: kPrimary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'Baru',
                              style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: kPrimary),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right,
                  size: 20, color: Colors.blueGrey.shade400),
            ],
          ),
        ),
      ),
    );
  }
}

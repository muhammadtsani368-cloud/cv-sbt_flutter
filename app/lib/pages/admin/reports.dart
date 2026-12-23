import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../shell.dart';

/// Laporan purchase order perusahaan.
class AdminReportsPage extends StatefulWidget {
  const AdminReportsPage({super.key});

  @override
  State<AdminReportsPage> createState() => _AdminReportsPageState();
}

class _AdminReportsPageState extends State<AdminReportsPage> {
  List<Map<String, dynamic>> _orders = const [];
  bool _loading = true;
  String _search = '';
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await api.get('/api/admin/reports', query: {
        if (_search.isNotEmpty) 'search': _search,
      });
      if (!mounted) return;
      setState(() {
        _orders = (res['orders'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showApiError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Laporan Purchase Order',
      current: 'reports',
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
                child: _body(),
              ),
            ),
    );
  }

  Widget _body() {
    final total = _orders.fold<num>(0, (sum, o) {
      final v = o['total_amount'];
      return sum + (v is num ? v : num.tryParse('$v') ?? 0);
    });

    return ContentWidth(
      maxWidth: 1400,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // --- Pencarian ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: _searchCtrl,
                textInputAction: TextInputAction.search,
                onSubmitted: (v) {
                  _search = v.trim();
                  _load();
                },
                decoration: const InputDecoration(
                  hintText: 'Cari nomor PO, pelanggan, atau perusahaan…',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // --- Ringkasan ---
          Wrap(
            spacing: 16,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${_orders.length} data purchase order ditampilkan',
                  style: TextStyle(color: Colors.blueGrey.shade600)),
              Text('Total nilai: ${formatRupiah(total)}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, color: kPrimary)),
            ],
          ),
          const SizedBox(height: 10),

          if (_orders.isEmpty)
            emptyState(Icons.assessment_outlined,
                'Tidak ada data laporan yang cocok dengan pencarian Anda.')
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    showCheckboxColumn: false,
                    columnSpacing: 24,
                    columns: const [
                      DataColumn(label: Text('No. PO')),
                      DataColumn(label: Text('No. Pesanan')),
                      DataColumn(label: Text('Pelanggan')),
                      DataColumn(label: Text('Perusahaan')),
                      DataColumn(label: Text('PIC')),
                      DataColumn(label: Text('Total'), numeric: true),
                      DataColumn(label: Text('Status')),
                    ],
                    rows: [
                      for (final o in _orders)
                        DataRow(
                          onSelectChanged: (_) {
                            final id = o['order_id'];
                            if (id != null) {
                              context.go('/admin/orders/$id');
                            }
                          },
                          cells: [
                            DataCell(Text('${o['po_number'] ?? '-'}')),
                            DataCell(Text('${o['order_number'] ?? '-'}')),
                            DataCell(Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${o['full_name'] ?? '-'}'),
                                Text(
                                  'Pelanggan #${o['customer_id'] ?? '-'}',
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color: Colors.blueGrey.shade500),
                                ),
                              ],
                            )),
                            DataCell(Text('${o['company_name'] ?? '-'}')),
                            DataCell(Text('${o['pic_name'] ?? '-'}')),
                            DataCell(Text(formatRupiah(o['total_amount']))),
                            DataCell(statusBadge(
                              '${o['order_status']}',
                              orderStatusLabel('${o['order_status']}'),
                            )),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

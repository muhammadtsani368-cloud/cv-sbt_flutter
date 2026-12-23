/// Formatter Bahasa Indonesia: rupiah, tanggal, label status.
library;

/// Rp250.000
String formatRupiah(dynamic value) {
  final n = (value is num ? value : num.tryParse('$value') ?? 0).round();
  final s = n.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return '${n < 0 ? '-' : ''}Rp$buf';
}

/// Tanggal dari ISO string server. Server menyimpan wall-clock + Z,
/// jadi TIDAK dikonversi timezone — cukup potong stringnya.
/// Input: `2026-07-09T07:33:50.000Z` → `09/07/2026`
String formatTanggal(dynamic iso, {bool withTime = false}) {
  final s = '$iso';
  if (s.length < 10) return '-';
  final y = s.substring(0, 4), m = s.substring(5, 7), d = s.substring(8, 10);
  if (!withTime || s.length < 16) return '$d/$m/$y';
  return '$d/$m/$y ${s.substring(11, 16)}';
}

/// `09/07/2026 07:33` (alias)
String formatWaktu(dynamic iso) => formatTanggal(iso, withTime: true);

const Map<String, String> orderStatusLabels = {
  'pending': 'Menunggu Verifikasi',
  'verified': 'Terverifikasi',
  'processing': 'Diproses',
  'ready_to_ship': 'Siap Dikirim',
  'shipped': 'Dikirim',
  'completed': 'Selesai',
  'cancelled': 'Dibatalkan',
};

const Map<String, String> paymentStatusLabels = {
  'pending': 'Menunggu Verifikasi',
  'verified': 'Diverifikasi',
  'rejected': 'Ditolak',
};

const Map<String, String> poStatusLabels = {
  'submitted': 'Terkirim',
  'approved': 'Disetujui',
  'rejected': 'Ditolak',
};

String orderStatusLabel(String? s) => orderStatusLabels[s] ?? s ?? '-';

/// Cetak dokumen HTML di tab baru (browser print dialog),
/// tanpa dependency eksternal. Hanya konten dokumen yang tercetak —
/// bukan seluruh UI aplikasi — dan hasilnya bisa disimpan sebagai PDF
/// dari dialog cetak browser.
library;

import 'package:web/web.dart' as web;

import '../core/format.dart';

String _escape(String? v) {
  final s = v ?? '-';
  return s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');
}

/// Buka `html` di tab baru dan cetak otomatis.
void printDocument(String html) {
  final win = web.window.open('about:blank', '_blank');
  if (win == null) return; // popup diblokir browser
  final doc = win.document;
  doc.write(html as dynamic);
  doc.close();
  win.print();
}

/// Halaman kosong + `<style>` untuk dokumen A4 cetak.
String _page(String body, {String title = 'CV SBT'}) {
  return '''
<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="utf-8">
<title>$title</title>
<style>
@page { size: A4; margin: 14mm 14mm 16mm 14mm; }
* { box-sizing: border-box; }
html, body { margin: 0; padding: 0; width: 210mm; min-height: 297mm; }
body { font-family: 'Segoe UI', sans-serif; font-size: 11pt; color: #1a2b3c; }
.header { border-bottom: 2.5pt solid #1565c0; padding-bottom: 8pt; margin-bottom: 14pt; }
.logo { font-size: 22pt; font-weight: 800; color: #1565c0; letter-spacing: 2pt; }
.subtitle { font-size: 8pt; color: #5a6b7d; margin-top: 2pt; }
.invoice-title { font-size: 14pt; font-weight: 700; margin-bottom: 4pt; }
.section { margin-bottom: 14pt; }
.section h2 { font-size: 11pt; font-weight: 700; margin: 0 0 4pt 0; color: #1a2b3c; border-bottom: 0.6pt solid #cfd8dc; padding-bottom: 3pt; }
table { border-collapse: collapse; width: 100%; margin-top: 4pt; }
th, td { border: 0.6pt solid #cfd8dc; padding: 4pt 6pt; font-size: 10pt; text-align: left; }
th { background: #eceff1; font-weight: 700; }
td.num, th.num { text-align: right; white-space: nowrap; }
.total-row td { font-weight: 700; font-size: 11pt; border-top: 1.1pt solid #1a2b3c; border-bottom: 1.1pt solid #1a2b3c; }
.kv td { border: none; padding: 1.5pt 0; font-size: 10pt; }
.kv td:first-child { width: 150pt; color: #5a6b7d; }
.sig { margin-top: 26pt; }
.sig > div { display: inline-block; width: 150pt; border-top: 0.7pt solid #1a2b3c; padding-top: 4pt; font-size: 8.5pt; color: #5a6b7d; text-align: center; margin-left: 30pt; vertical-align: top; }
.foot { font-size: 8pt; color: #8a97a5; margin-top: 14pt; border-top: 0.6pt solid #cfd8dc; padding-top: 6pt; }
</style>
</head>
<body>
$body
</body>
</html>
''';
}

/// Invoice pesanan selesai — dari data yang sudah dimuat server,
/// cocok untuk individual dan corporate.
String invoiceHtml({
  required String title,
  required Map<String, dynamic> order,
  required List<dynamic> items,
  required Map<String, dynamic>? payment,
  required Map<String, dynamic> customer,
}) {
  final number = '${order['order_number'] ?? '-'}';
  final status = orderStatusLabel('${order['status']}');
  final date = formatTanggal(order['created_at']);
  final address = (customer['address'] ?? customer['company_address']) ?? '-';
  final city = '${customer['city'] ?? ''}';
  final postal = '${customer['postal_code'] ?? ''}';
  final full = '${customer['nama_lengkap'] ?? customer['full_name'] ?? '-'}';
  final company = '${customer['company_name'] ?? ''}';
  final total = num.tryParse('${order['total_amount'] ?? 0}') ?? 0;

  final rows = <String>[];
  var subtotal = 0;
  for (final raw in items) {
    final item = raw as Map<String, dynamic>;
    final qty = num.tryParse('${item['quantity'] ?? 0}') ?? 0;
    final price = num.tryParse('${item['unit_price'] ?? 0}') ?? 0;
    final line = num.tryParse('${item['subtotal'] ?? price * qty}') ?? (price * qty);
    subtotal += line.round();
    rows.add('''
<tr>
  <td>${_escape('${item['product_name']}')}</td>
  <td class="num">${qty.round()}</td>
  <td class="num">${formatRupiah(price)}</td>
  <td class="num">${formatRupiah(line)}</td>
</tr>
''');
  }

  final paymentBlock = payment != null && payment.isNotEmpty
      ? '''
<table class="kv">
<tr><td>Status</td><td>: ${_escape(orderStatusLabel('${payment['status']}'))}</td></tr>
<tr><td>Nominal</td><td>: ${formatRupiah(payment['amount_paid'])}</td></tr>
<tr><td>Metode</td><td>: ${_escape('${payment['payment_method']}')}</td></tr>
</table>
'''
      : '';

  return _page('''
<div class="header">
  <div class="logo">CV SBT</div>
  <div class="subtitle">Sumberdaya Bahan Tani · Jl. Nurl Huda</div>
</div>
<div class="invoice-title">INVOICE $number</div>

<div class="section">
  <h2>Pelanggan</h2>
  <table class="kv">
    <tr><td>Nama</td><td>: ${_escape(full)}</td></tr>
    ${company.isNotEmpty ? '<tr><td>Perusahaan</td><td>: ${_escape(company)}</td></tr>' : ''}
    <tr><td>Alamat</td><td>: ${_escape(address)}</td></tr>
    ${city.isNotEmpty ? '<tr><td>Kota</td><td>: ${_escape(city)}</td></tr>' : ''}
    ${postal.isNotEmpty ? '<tr><td>Kode Pos</td><td>: ${_escape(postal)}</td></tr>' : ''}
  </table>
</div>

<div class="section">
  <h2>Pesanan</h2>
  <table class="kv">
    <tr><td>No. Pesanan</td><td>: ${_escape(number)}</td></tr>
    <tr><td>Tanggal</td><td>: $date</td></tr>
    <tr><td>Status</td><td>: $_escape(status)</td></tr>
    <tr><td>Total</td><td>: ${formatRupiah(total)}</td></tr>
  </table>
</div>

<div class="section">
  <h2>Rincian Produk</h2>
  <table>
    <thead><tr><th>Produk</th><th class="num">Qty</th><th class="num">Harga</th><th class="num">Subtotal</th></tr></thead>
    <tbody>${rows.join('')}</tbody>
  </table>
  <table style="margin-top: 6pt"><tr><td class="num">Total</td><td class="num">${formatRupiah(subtotal)}</td></tr></table>
</div>

${paymentBlock.isNotEmpty ? '''
<div class="section">
  <h2>Pembayaran</h2>
  $paymentBlock
</div>
''' : ''}

<div class="foot">Dokumen ini dicetak dari sistem CV SBT. Tidak memerlukan tanda tangan.</div>
''', title: title);
}

/// Dokumen PO siap cetak — dari data yang sudah dimuat server.
String poHtml({
  required String title,
  required Map<String, dynamic> order,
  required Map<String, dynamic>? po,
  required List<dynamic> items,
  required Map<String, dynamic> company,
  required Map<String, dynamic> contact,
}) {
  final poNumber = '${po?['po_number'] ?? '-'}';
  final orderNumber = '${order['order_number'] ?? '-'}';
  final companyName = '${company['company_name'] ?? company['name'] ?? '-'}';
  final contactName = '${contact['full_name'] ?? '-'}';
  final contactEmail = '${contact['email'] ?? '-'}';
  final contactPhone = '${contact['phone_number'] ?? '-'}';
  final date = formatTanggal(order['created_at']);
  final address = '${order['shipping_address'] ?? '-'}';

  final rows = <String>[];
  var subtotal = 0;
  for (final raw in items) {
    final item = raw as Map<String, dynamic>;
    final qty = num.tryParse('${item['quantity'] ?? 0}') ?? 0;
    final price = num.tryParse('${item['unit_price'] ?? 0}') ?? 0;
    final line = num.tryParse('${item['subtotal'] ?? price * qty}') ?? (price * qty);
    subtotal += line.round();
    rows.add('''
<tr>
  <td>${_escape('${item['product_name']}')}</td>
  <td class="num">${qty.round()}</td>
  <td class="num">${formatRupiah(price)}</td>
  <td class="num">${formatRupiah(line)}</td>
</tr>
''');
  }

  return _page('''
<div class="header">
  <div class="logo">CV SBT</div>
  <div class="subtitle">Sumberdaya Bahan Tani · Jl. Nurl Huda</div>
</div>
<div class="invoice-title">PURCHASE ORDER $poNumber</div>

<div class="section">
  <h2>Perusahaan</h2>
  <table class="kv">
    <tr><td>Nama</td><td>: ${_escape(companyName)}</td></tr>
    <tr><td>Kontak</td><td>: ${_escape(contactName)}</td></tr>
    <tr><td>Email</td><td>: $_escape(contactEmail)</td></tr>
    <tr><td>Telepon</td><td>: $_escape(contactPhone)</td></tr>
  </table>
</div>

<div class="section">
  <h2>Pesanan</h2>
  <table class="kv">
    <tr><td>No. Pesanan</td><td>: ${_escape(orderNumber)}</td></tr>
    <tr><td>Tanggal</td><td>: $date</td></tr>
    <tr><td>Alamat Kirim</td><td>: ${_escape(address)}</td></tr>
  </table>
</div>

<div class="section">
  <h2>Rincian Produk</h2>
  <table>
    <thead><tr><th>Produk</th><th class="num">Qty</th><th class="num">Harga</th><th class="num">Subtotal</th></tr></thead>
    <tbody>${rows.join('')}</tbody>
  </table>
  <table style="margin-top: 6pt"><tr><td class="num">Total</td><td class="num">${formatRupiah(subtotal)}</td></tr></table>
</div>

<div class="sig">
  <div>${_escape(contactName)}<br>Perusahaan</div>
  <div>CV SBT</div>
</div>

<div class="foot">Dokumen ini dicetak dari sistem CV SBT.</div>
''', title: title);
}

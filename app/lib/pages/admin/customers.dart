import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../shell.dart';

/// Daftar pelanggan (individu & perusahaan) + pencarian.
class AdminCustomersPage extends StatefulWidget {
  const AdminCustomersPage({super.key});

  @override
  State<AdminCustomersPage> createState() => _AdminCustomersPageState();
}

class _AdminCustomersPageState extends State<AdminCustomersPage> {
  List<Map<String, dynamic>> _customers = const [];
  bool _loading = true;
  String _keyword = '';
  String _userType = '';
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await api.get('/api/admin/customers', query: {
        if (_keyword.isNotEmpty) 'keyword': _keyword,
        if (_userType.isNotEmpty) 'user_type': _userType,
      });
      if (!mounted) return;
      setState(() {
        _customers = (res['customers'] as List<dynamic>? ?? const [])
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
      title: 'Kelola Pelanggan',
      current: 'customers',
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
    return ContentWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // --- Pencarian + filter ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  TextField(
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (v) {
                      _keyword = v.trim();
                      _load();
                    },
                    decoration: const InputDecoration(
                      hintText: 'Cari nama / email pelanggan…',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                      suffixIcon: Icon(Icons.subdirectory_arrow_right),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text('Tipe:',
                          style: TextStyle(
                              fontSize: 13,
                              color: Colors.blueGrey.shade700)),
                      const SizedBox(width: 8),
                      DropdownButton<String>(
                        value: _userType,
                        isDense: true,
                        items: const [
                          DropdownMenuItem(
                              value: '', child: Text('Semua')),
                          DropdownMenuItem(
                              value: 'individual',
                              child: Text('Individu')),
                          DropdownMenuItem(
                              value: 'corporate',
                              child: Text('Perusahaan')),
                        ],
                        onChanged: (v) {
                          _userType = v ?? '';
                          _load();
                        },
                      ),
                      const Spacer(),
                      Text('${_customers.length} pelanggan',
                          style: TextStyle(
                              fontSize: 12.5,
                              color: Colors.blueGrey.shade600)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          if (_customers.isEmpty)
            emptyState(Icons.people_outline,
                'Tidak ada pelanggan yang cocok dengan pencarian Anda.')
          else
            Column(
              children: [for (final c in _customers) _row(c)],
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _row(Map<String, dynamic> c) {
    final name = '${c['full_name']}';
    final type = '${c['user_type']}';
    final active = '${c['status']}' == 'active';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => context.go('/admin/customers/${c['id']}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor:
                    (type == 'corporate' ? kPrimary : kAccent)
                        .withValues(alpha: 0.18),
                child: Text(
                  name.isNotEmpty ? name.characters.first.toUpperCase() : '?',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color:
                        type == 'corporate' ? kPrimaryDark : Colors.orange.shade900,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        style:
                            const TextStyle(fontWeight: FontWeight.w600)),
                    Text('${c['email']}',
                        style: TextStyle(
                            fontSize: 13,
                            color: Colors.blueGrey.shade600)),
                    const SizedBox(height: 4),
                    Text(type == 'corporate' ? 'Perusahaan' : 'Individu',
                        style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.blueGrey.shade500)),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: (active ? Colors.green : Colors.red)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: (active ? Colors.green : Colors.red)
                        .withValues(alpha: 0.5),
                  ),
                ),
                child: Text(
                  active ? 'Aktif' : 'Nonaktif',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: active
                        ? Colors.green.shade800
                        : Colors.red.shade700,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right, color: Colors.blueGrey),
            ],
          ),
        ),
      ),
    );
  }
}

// ======================================================== DETAIL PELANGGAN

class AdminCustomerDetailPage extends StatefulWidget {
  final int customerId;
  const AdminCustomerDetailPage({super.key, required this.customerId});

  @override
  State<AdminCustomerDetailPage> createState() =>
      _AdminCustomerDetailPageState();
}

class _AdminCustomerDetailPageState extends State<AdminCustomerDetailPage> {
  Map<String, dynamic>? _customer;
  bool _loading = true;
  bool _saving = false;
  bool _formInit = false;

  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();

  // individual
  final _address = TextEditingController();
  final _city = TextEditingController();
  final _postal = TextEditingController();

  // corporate
  final _company = TextEditingController();
  final _companyAddress = TextEditingController();
  final _picName = TextEditingController();
  final _picPhone = TextEditingController();
  final _picEmail = TextEditingController();
  final _taxId = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      _name, _email, _phone, _address, _city, _postal, _company,
      _companyAddress, _picName, _picPhone, _picEmail, _taxId,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _type => '${_customer?['user_type']}';

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await api.get('/api/admin/customers/${widget.customerId}');
      if (!mounted) return;
      final customer = res['customer'] as Map<String, dynamic>?;
      final profile = res['profile'] as Map<String, dynamic>?;
      setState(() {
        _customer = customer;
        _loading = false;
      });
      if (!_formInit && customer != null) {
        _formInit = true;
        _name.text = '${customer['full_name'] ?? ''}';
        _email.text = '${customer['email'] ?? ''}';
        _phone.text = '${customer['phone_number'] ?? ''}';
        if (profile != null) {
          _address.text = '${profile['address'] ?? ''}';
          _city.text = '${profile['city'] ?? ''}';
          _postal.text = '${profile['postal_code'] ?? ''}';
          _company.text = '${profile['company_name'] ?? ''}';
          _companyAddress.text = '${profile['company_address'] ?? ''}';
          _picName.text = '${profile['pic_name'] ?? ''}';
          _picPhone.text = '${profile['pic_phone'] ?? ''}';
          _picEmail.text = '${profile['pic_email'] ?? ''}';
          _taxId.text = '${profile['tax_id'] ?? ''}';
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showApiError(context, e);
      }
    }
  }

  String? _req(TextEditingController c, [String msg = 'Wajib diisi']) =>
      c.text.trim().isEmpty ? msg : null;

  Future<void> _save() async {
    final err = _req(_name, 'Nama lengkap wajib diisi') ??
        (!_email.text.contains('@') ? 'Email tidak valid' : null) ??
        (_type == 'individual'
            ? _req(_address, 'Alamat wajib diisi')
            : _req(_company, 'Nama perusahaan wajib diisi') ??
                _req(_companyAddress, 'Alamat perusahaan wajib diisi'));
    if (err != null) {
      showApiError(context, ApiException(err));
      return;
    }

    final body = <String, dynamic>{
      'full_name': _name.text.trim(),
      'email': _email.text.trim(),
      'phone_number': _phone.text.trim(),
    };
    if (_type == 'individual') {
      body['address'] = _address.text.trim();
      body['city'] = _city.text.trim();
      body['postal_code'] = _postal.text.trim();
    } else {
      body['company_name'] = _company.text.trim();
      body['company_address'] = _companyAddress.text.trim();
      body['city'] = _city.text.trim();
      body['postal_code'] = _postal.text.trim();
      body['pic_name'] = _picName.text.trim();
      body['pic_phone'] = _picPhone.text.trim();
      body['pic_email'] = _picEmail.text.trim();
      body['tax_id'] = _taxId.text.trim();
    }

    setState(() => _saving = true);
    try {
      final res =
          await api.post('/api/admin/customers/${widget.customerId}', body);
      if (!mounted) return;
      showSuccess(context, '${res['message']}');
      _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggleStatus() async {
    try {
      final res = await api
          .post('/api/admin/customers/${widget.customerId}/toggle-status');
      if (!mounted) return;
      showSuccess(context, '${res['message']}');
      _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _resetPassword() async {
    final newPass = TextEditingController();
    final confirm = TextEditingController();

    final done = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Reset Password'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: newPass,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Password Baru *',
                  hintText: 'Minimal 6 karakter',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirm,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'Ulangi Password Baru *'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () async {
              if (newPass.text.length < 6) {
                showApiError(c, ApiException('Password minimal 6 karakter.'));
                return;
              }
              if (newPass.text != confirm.text) {
                showApiError(
                    c, ApiException('Konfirmasi password tidak sama.'));
                return;
              }
              try {
                final res = await api.post(
                    '/api/admin/customers/${widget.customerId}/reset-password',
                    {
                      'new_password': newPass.text,
                      'confirm_password': confirm.text,
                    });
                if (c.mounted) Navigator.pop(c, true);
                if (mounted) showSuccess(context, '${res['message']}');
              } catch (e) {
                if (c.mounted) showApiError(c, e);
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    newPass.dispose();
    confirm.dispose();
    if (done == true) _load();
  }

  Future<void> _deactivate() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Konfirmasi'),
        content: Text(
            'Nonaktifkan akun "${_customer?['full_name']}"? Pelanggan ini '
            'tidak dapat masuk sampai diaktifkan kembali.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Nonaktifkan Akun'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final res =
          await api.post('/api/admin/customers/${widget.customerId}/delete');
      if (!mounted) return;
      showSuccess(context, '${res['message']}');
      context.go('/admin/customers');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Detail Pelanggan',
      current: 'customers',
      child: _loading
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              ),
            )
          : _customer == null
              ? emptyState(Icons.person_off_outlined,
                  'Pelanggan tidak ditemukan.')
              : SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: _body(),
                ),
    );
  }

  Widget _field(TextEditingController c, String label,
      {bool isRequired = false,
      bool multiline = false,
      TextInputType? keyboardType,
      IconData? icon}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        maxLines: multiline ? 2 : 1,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: isRequired ? '$label *' : label,
          prefixIcon: icon != null ? Icon(icon, size: 20) : null,
          alignLabelWithHint: multiline,
        ),
      ),
    );
  }

  Widget _body() {
    final c = _customer!;
    final active = '${c['status']}' == 'active';
    final type = _type;
    final rawName = '${c['full_name'] ?? ''}';
    final initial = rawName.isEmpty ? '?' : rawName.characters.first.toUpperCase();

    return ContentWidth(
      maxWidth: 900,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextButton.icon(
            onPressed: () => context.go('/admin/customers'),
            icon: const Icon(Icons.arrow_back, size: 18),
            label: const Text('Kembali ke daftar pelanggan'),
          ),

          // --- Ringkasan + aksi ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  CircleAvatar(
                    backgroundColor: kPrimary.withValues(alpha: 0.14),
                    child: Text(
                      initial,
                      style: const TextStyle(
                          color: kPrimaryDark, fontWeight: FontWeight.bold),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${c['full_name']}',
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w600)),
                      Text('${c['email']}',
                          style: TextStyle(
                              fontSize: 13,
                              color: Colors.blueGrey.shade600)),
                    ],
                  ),
                  Text(type == 'corporate' ? 'Perusahaan' : 'Individu'),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: (active ? Colors.green : Colors.red)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: (active ? Colors.green : Colors.red)
                            .withValues(alpha: 0.5),
                      ),
                    ),
                    child: Text(
                      active ? 'Aktif' : 'Nonaktif',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: active
                            ? Colors.green.shade800
                            : Colors.red.shade700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  OutlinedButton.icon(
                    onPressed: _toggleStatus,
                    icon: Icon(
                        active ? Icons.block : Icons.check_circle_outline,
                        size: 18),
                    label: Text(
                        active ? 'Nonaktifkan' : 'Aktifkan'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _resetPassword,
                    icon: const Icon(Icons.key_outlined, size: 18),
                    label: const Text('Reset Password'),
                  ),
                  if (active)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.red.shade700,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _deactivate,
                      icon:
                          const Icon(Icons.person_off_outlined, size: 18),
                      label: const Text('Nonaktifkan Akun'),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // --- Form edit ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Ubah Data Pelanggan',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const Divider(height: 24),
                  _field(_name, 'Nama Lengkap',
                      isRequired: true, icon: Icons.badge_outlined),
                  _field(_email, 'Email',
                      isRequired: true,
                      keyboardType: TextInputType.emailAddress,
                      icon: Icons.email_outlined),
                  _field(_phone, 'Nomor Telepon',
                      keyboardType: TextInputType.phone,
                      icon: Icons.phone_outlined),
                  const SizedBox(height: 4),
                  Text(
                    type == 'corporate'
                        ? 'Data Perusahaan'
                        : 'Data Profil Individu',
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  if (type == 'individual') ...[
                    _field(_address, 'Alamat',
                        isRequired: true,
                        multiline: true,
                        icon: Icons.home_outlined),
                    Row(
                      children: [
                        Expanded(child: _field(_city, 'Kota')),
                        const SizedBox(width: 12),
                        Expanded(child: _field(_postal, 'Kode Pos')),
                      ],
                    ),
                  ] else ...[
                    _field(_company, 'Nama Perusahaan',
                        isRequired: true,
                        icon: Icons.business_outlined),
                    _field(_companyAddress, 'Alamat Perusahaan',
                        isRequired: true,
                        multiline: true,
                        icon: Icons.location_on_outlined),
                    Row(
                      children: [
                        Expanded(child: _field(_city, 'Kota')),
                        const SizedBox(width: 12),
                        Expanded(child: _field(_postal, 'Kode Pos')),
                      ],
                    ),
                    _field(_picName, 'Nama PIC', icon: Icons.badge_outlined),
                    Row(
                      children: [
                        Expanded(
                            child: _field(_picPhone, 'Telepon PIC',
                                keyboardType: TextInputType.phone)),
                        const SizedBox(width: 12),
                        Expanded(
                            child: _field(_picEmail, 'Email PIC',
                                keyboardType: TextInputType.emailAddress)),
                      ],
                    ),
                    _field(_taxId, 'NPWP / Tax ID'),
                  ],
                  const SizedBox(height: 4),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.save_outlined, size: 18),
                    label: const Text('Simpan Perubahan'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

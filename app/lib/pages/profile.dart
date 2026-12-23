import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/theme.dart';
import '../state/auth.dart';
import 'shell.dart';

/// Profil pelanggan: edit data, ubah password, dan sesi akun.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _pwFormKey = GlobalKey<FormState>();

  Map<String, dynamic> _user = const {};
  String _type = 'individual';

  bool _loading = true;
  bool _saving = false;
  bool _pwSaving = false;

  // Data akun
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();

  // Individual
  final _address = TextEditingController();
  final _city = TextEditingController();
  final _postal = TextEditingController();

  // Corporate
  final _company = TextEditingController();
  final _companyAddress = TextEditingController();
  final _picName = TextEditingController();
  final _picPhone = TextEditingController();
  final _picEmail = TextEditingController();
  final _taxId = TextEditingController();

  // Password
  final _currentPw = TextEditingController();
  final _newPw = TextEditingController();
  final _confirmPw = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      _name, _email, _phone, _address, _city, _postal,
      _company, _companyAddress, _picName, _picPhone, _picEmail, _taxId,
      _currentPw, _newPw, _confirmPw,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('/api/profile');
      if (!mounted) return;
      final user = res['user'] as Map<String, dynamic>? ?? const {};
      final profile = res['profile'] as Map<String, dynamic>?;
      setState(() {
        _user = user;
        _type = '${user['user_type'] ?? 'individual'}';
        _loading = false;

        _name.text = '${user['full_name'] ?? ''}';
        _email.text = '${user['email'] ?? ''}';
        _phone.text = '${user['phone_number'] ?? ''}';

        if (_type == 'individual') {
          _address.text = '${profile?['address'] ?? ''}';
          _city.text = '${profile?['city'] ?? ''}';
          _postal.text = '${profile?['postal_code'] ?? ''}';
        } else {
          _company.text = '${profile?['company_name'] ?? ''}';
          _companyAddress.text = '${profile?['company_address'] ?? ''}';
          _city.text = '${profile?['city'] ?? ''}';
          _postal.text = '${profile?['postal_code'] ?? ''}';
          _picName.text = '${profile?['pic_name'] ?? ''}';
          _picPhone.text = '${profile?['pic_phone'] ?? ''}';
          _picEmail.text = '${profile?['pic_email'] ?? ''}';
          _taxId.text = '${profile?['tax_id'] ?? ''}';
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showApiError(context, e);
      }
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);

    try {
      final body = <String, dynamic>{
        'full_name': _name.text.trim(),
        'email': _email.text.trim(),
        'phone_number': _phone.text.trim(),
      };
      if (_type == 'individual') {
        body
          ..['address'] = _address.text.trim()
          ..['city'] = _city.text.trim()
          ..['postal_code'] = _postal.text.trim();
      } else {
        body
          ..['company_name'] = _company.text.trim()
          ..['company_address'] = _companyAddress.text.trim()
          ..['city'] = _city.text.trim()
          ..['postal_code'] = _postal.text.trim()
          ..['pic_name'] = _picName.text.trim()
          ..['pic_phone'] = _picPhone.text.trim()
          ..['pic_email'] = _picEmail.text.trim()
          ..['tax_id'] = _taxId.text.trim();
      }

      final res = await api.post('/api/profile', body);
      if (!mounted) return;

      // Sinkronkan state lokal agar tampilan ikut berubah.
      setState(() {
        _user = {..._user, 'full_name': _name.text.trim(), 'email': _email.text.trim(), 'phone_number': _phone.text.trim()};
      });
      showSuccess(context, '${res['message'] ?? 'Profil berhasil diperbarui.'}');
      await context.read<AuthState>().refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changePassword() async {
    if (!(_pwFormKey.currentState?.validate() ?? false)) return;
    setState(() => _pwSaving = true);

    try {
      final res = await api.post('/api/profile/change-password', {
        'current_password': _currentPw.text,
        'new_password': _newPw.text,
        'confirm_password': _confirmPw.text,
      });
      if (!mounted) return;
      showSuccess(context, '${res['message'] ?? 'Password berhasil diubah.'}');
      _currentPw.clear();
      _newPw.clear();
      _confirmPw.clear();
      _pwFormKey.currentState?.reset();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _pwSaving = false);
    }
  }

  Future<void> _logout() async {
    await context.read<AuthState>().logout();
    if (mounted) context.go('/login');
  }

  String? _req(String? v, [String msg = 'Wajib diisi']) =>
      (v == null || v.trim().isEmpty) ? msg : null;

  String _typeLabel(String? t) {
    switch (t) {
      case 'individual':
        return 'Pelanggan Individu';
      case 'corporate':
        return 'Perusahaan';
      case 'admin':
        return 'Admin';
      default:
        return t ?? '-';
    }
  }

  String _statusLabel(String? s) {
    switch (s) {
      case 'active':
        return 'Aktif';
      case 'inactive':
        return 'Nonaktif';
      default:
        return s ?? '-';
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Profil Saya',
      current: 'profile',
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
        _profileForm(),
        const SizedBox(height: 12),
        _passwordForm(),
        const SizedBox(height: 12),
        _accountCard(),
        const SizedBox(height: 24),
      ],
    );
  }

  // ------------------------------------------------------------ profil

  Widget _profileForm() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Informasi Profil',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 14),
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(
                    labelText: 'Nama Lengkap *',
                    prefixIcon: Icon(Icons.badge_outlined)),
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (t.length < 3 || t.length > 100) {
                    return 'Nama lengkap harus 3-100 karakter';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                    labelText: 'Email *',
                    prefixIcon: Icon(Icons.email_outlined)),
                validator: (v) =>
                    (v == null || !v.contains('@')) ? 'Email tidak valid' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                decoration: const InputDecoration(
                    labelText: 'No. Telepon',
                    prefixIcon: Icon(Icons.phone_outlined)),
                validator: (v) => (v ?? '').trim().length > 20
                    ? 'Nomor telepon maksimal 20 karakter'
                    : null,
              ),
              if (_type == 'individual') ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _address,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Alamat *',
                    alignLabelWithHint: true,
                    prefixIcon: Icon(Icons.home_outlined),
                  ),
                  validator: _req,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _city,
                        decoration:
                            const InputDecoration(labelText: 'Kota'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _postal,
                        decoration:
                            const InputDecoration(labelText: 'Kode Pos'),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _company,
                  decoration: const InputDecoration(
                      labelText: 'Nama Perusahaan',
                      prefixIcon: Icon(Icons.business_outlined)),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _companyAddress,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Alamat Perusahaan *',
                    alignLabelWithHint: true,
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                  validator: _req,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _city,
                        decoration:
                            const InputDecoration(labelText: 'Kota'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _postal,
                        decoration:
                            const InputDecoration(labelText: 'Kode Pos'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _picName,
                  decoration: const InputDecoration(
                      labelText: 'Nama PIC',
                      prefixIcon: Icon(Icons.person_outline)),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _picPhone,
                        decoration: const InputDecoration(
                            labelText: 'Telepon PIC'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _picEmail,
                        decoration: const InputDecoration(
                            labelText: 'Email PIC'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _taxId,
                  decoration: const InputDecoration(
                      labelText: 'NPWP / Tax ID',
                      prefixIcon: Icon(Icons.account_balance_outlined)),
                ),
              ],
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save_outlined, size: 18),
                label: Text(_saving ? 'Menyimpan…' : 'Simpan Perubahan'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------------- password

  Widget _passwordForm() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _pwFormKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Ubah Password',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 14),
              TextFormField(
                controller: _currentPw,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'Password Saat Ini *',
                    prefixIcon: Icon(Icons.lock_outline)),
                validator: _req,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _newPw,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'Password Baru *',
                    prefixIcon: Icon(Icons.lock_reset)),
                validator: (v) => (v == null || v.length < 6)
                    ? 'Password minimal 6 karakter'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirmPw,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'Ulangi Password Baru *',
                    prefixIcon: Icon(Icons.lock_outline)),
                validator: (v) =>
                    v != _newPw.text ? 'Konfirmasi password tidak sama' : null,
              ),
              const SizedBox(height: 18),
              FilledButton.tonalIcon(
                onPressed: _pwSaving ? null : _changePassword,
                icon: _pwSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.password, size: 18),
                label: Text(
                    _pwSaving ? 'Memproses…' : 'Ubah Password'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------- akun

  Widget _accountCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Informasi Akun',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            _kv('Email', '${_user['email'] ?? '-'}'),
            _kv('Tipe Akun', _typeLabel('${_user['user_type'] ?? _type}')),
            _kv('Status', _statusLabel('${_user['status'] ?? '-'}')),
            const Divider(height: 24),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _logout,
                icon: Icon(Icons.logout, size: 18, color: Colors.red.shade700),
                label: Text('Keluar',
                    style: TextStyle(color: Colors.red.shade700)),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: Colors.red.shade300),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kv(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(label,
                style:
                    TextStyle(fontSize: 13, color: Colors.blueGrey.shade600)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/theme.dart';
import '../state/auth.dart';

/// Kartu form terpusat untuk halaman auth.
class _AuthCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;
  const _AuthCard(
      {required this.title, required this.subtitle, required this.child});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1565C0),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(
                      child: SbtLogo(size: 72),
                    ),
                    const SizedBox(height: 14),
                    Text(title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(subtitle,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.blueGrey.shade600, fontSize: 13)),
                    const SizedBox(height: 22),
                    child,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ===================================================================== LOGIN

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _obscure = true;

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await context
          .read<AuthState>()
          .login(_email.text.trim(), _password.text);
      // Router redirect otomatis membawa ke home sesuai role.
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthCard(
      title: 'Masuk ke CV SBT',
      subtitle: 'Silakan masuk dengan akun Anda',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.email_outlined),
              ),
              validator: (v) =>
                  (v == null || !v.contains('@')) ? 'Email tidak valid' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _password,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: 'Password',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(
                      _obscure ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              validator: (v) =>
                  (v == null || v.length < 6) ? 'Password minimal 6 karakter' : null,
              onFieldSubmitted: (_) => _submit(),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => context.go('/forgot-password'),
                child: const Text('Lupa password?'),
              ),
            ),
            const SizedBox(height: 6),
            FilledButton(
              onPressed: _loading ? null : _submit,
              child: _loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text('Masuk'),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('Belum punya akun?'),
                TextButton(
                  onPressed: () => context.go('/register'),
                  child: const Text('Daftar sekarang'),
                ),
              ],
            ),
            TextButton(
              onPressed: () => context.go('/products'),
              child: const Text('Lihat katalog produk →'),
            ),
          ],
        ),
      ),
    );
  }
}

// ================================================================== REGISTER

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  bool _loading = false;
  bool _obscure = true;
  String _type = 'individual';

  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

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
  void dispose() {
    for (final c in [
      _name, _email, _phone, _password, _confirm, _address, _city, _postal,
      _company, _companyAddress, _picName, _picPhone, _picEmail, _taxId,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final body = <String, dynamic>{
        'full_name': _name.text.trim(),
        'email': _email.text.trim(),
        'password': _password.text,
        'user_type': _type,
        if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
      };
      if (_type == 'individual') {
        body['address'] = _address.text.trim();
        if (_city.text.trim().isNotEmpty) body['city'] = _city.text.trim();
        if (_postal.text.trim().isNotEmpty) {
          body['postal_code'] = _postal.text.trim();
        }
      } else {
        body['company_name'] = _company.text.trim();
        body['company_address'] = _companyAddress.text.trim();
        body['pic_name'] = _picName.text.trim();
        if (_picPhone.text.trim().isNotEmpty) {
          body['pic_phone'] = _picPhone.text.trim();
        }
        if (_picEmail.text.trim().isNotEmpty) {
          body['pic_email'] = _picEmail.text.trim();
        }
        if (_taxId.text.trim().isNotEmpty) body['tax_id'] = _taxId.text.trim();
        if (_city.text.trim().isNotEmpty) body['city'] = _city.text.trim();
        if (_postal.text.trim().isNotEmpty) {
          body['postal_code'] = _postal.text.trim();
        }
      }
      await context.read<AuthState>().register(body);
      if (mounted) showSuccess(context, 'Pendaftaran berhasil. Selamat datang!');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? _req(String? v, [String msg = 'Wajib diisi']) =>
      (v == null || v.trim().isEmpty) ? msg : null;

  @override
  Widget build(BuildContext context) {
    return _AuthCard(
      title: 'Daftar Akun Baru',
      subtitle: 'Buat akun untuk mulai berbelanja di CV SBT',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                    value: 'individual',
                    label: Text('Pelanggan Individu'),
                    icon: Icon(Icons.person_outline)),
                ButtonSegment(
                    value: 'corporate',
                    label: Text('Perusahaan'),
                    icon: Icon(Icons.business_outlined)),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(
                  labelText: 'Nama Lengkap *', prefixIcon: Icon(Icons.badge_outlined)),
              validator: (v) {
                final t = (v ?? '').trim();
                if (t.length < 3 || t.length > 100) {
                  return 'Nama lengkap harus 3-100 karakter';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                  labelText: 'Email *', prefixIcon: Icon(Icons.email_outlined)),
              validator: (v) =>
                  (v == null || !v.contains('@')) ? 'Email tidak valid' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              decoration: const InputDecoration(
                  labelText: 'No. Telepon',
                  prefixIcon: Icon(Icons.phone_outlined)),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _password,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: 'Password *',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              validator: (v) =>
                  (v == null || v.length < 6) ? 'Password minimal 6 karakter' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _confirm,
              obscureText: _obscure,
              decoration: const InputDecoration(
                  labelText: 'Ulangi Password *',
                  prefixIcon: Icon(Icons.lock_outline)),
              validator: (v) =>
                  v != _password.text ? 'Konfirmasi password tidak sama' : null,
            ),
            const Divider(height: 30),
            if (_type == 'individual') ...[
              TextFormField(
                controller: _address,
                maxLines: 2,
                decoration: const InputDecoration(
                    labelText: 'Alamat *',
                    alignLabelWithHint: true,
                    prefixIcon: Icon(Icons.home_outlined)),
                validator: _req,
              ),
              const SizedBox(height: 14),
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
              TextFormField(
                controller: _company,
                decoration: const InputDecoration(
                    labelText: 'Nama Perusahaan *',
                    prefixIcon: Icon(Icons.business_outlined)),
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (t.length < 3 || t.length > 100) {
                    return 'Nama perusahaan harus 3-100 karakter';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _companyAddress,
                maxLines: 2,
                decoration: const InputDecoration(
                    labelText: 'Alamat Perusahaan *',
                    alignLabelWithHint: true,
                    prefixIcon: Icon(Icons.location_on_outlined)),
                validator: _req,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _picName,
                decoration: const InputDecoration(
                    labelText: 'Nama PIC (Penanggung Jawab) *',
                    prefixIcon: Icon(Icons.badge_outlined)),
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (t.length < 3 || t.length > 100) {
                    return 'Nama PIC harus 3-100 karakter';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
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
                      decoration:
                          const InputDecoration(labelText: 'Email PIC'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _taxId,
                      decoration:
                          const InputDecoration(labelText: 'NPWP / Tax ID'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _city,
                      decoration: const InputDecoration(labelText: 'Kota'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 22),
            FilledButton(
              onPressed: _loading ? null : _submit,
              child: _loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text('Daftar'),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('Sudah punya akun?'),
                TextButton(
                  onPressed: () => context.go('/login'),
                  child: const Text('Masuk'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================ LUPA PASSWORD

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _token = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  bool _tokenSent = false;

  Future<void> _requestToken() async {
    if (!_email.text.contains('@')) {
      showApiError(context, ApiException('Email tidak valid'));
      return;
    }
    setState(() => _loading = true);
    try {
      final res = await api.post(
          '/api/auth/forgot-password', {'email': _email.text.trim()});
      _token.text = '${res['token'] ?? ''}';
      if (mounted) {
        setState(() => _tokenSent = true);
        showSuccess(
            context,
            'Token verifikasi dibuat. Salin token di bawah untuk '
            'mereset password (belum ada email otomatis).');
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reset() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final res = await api.post('/api/auth/reset-password', {
        'token': _token.text.trim(),
        'password': _password.text,
        'password_confirm': _confirm.text,
      });
      if (mounted) {
        showSuccess(context, '${res['message'] ?? 'Password berhasil diatur ulang.'}');
        context.go('/login');
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthCard(
      title: 'Lupa Password',
      subtitle: 'Masukkan email untuk mendapatkan token reset',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                  labelText: 'Email', prefixIcon: Icon(Icons.email_outlined)),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _loading ? null : _requestToken,
              child: const Text('Minta Token Reset'),
            ),
            if (_tokenSent) ...[
              const Divider(height: 30),
              const Text('Token:',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              TextFormField(
                controller: _token,
                decoration: const InputDecoration(
                    labelText: 'Token Verifikasi',
                    prefixIcon: Icon(Icons.key_outlined)),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'Password Baru *',
                    prefixIcon: Icon(Icons.lock_outline)),
                validator: (v) => (v == null || v.length < 6)
                    ? 'Password minimal 6 karakter'
                    : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _confirm,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'Ulangi Password Baru *',
                    prefixIcon: Icon(Icons.lock_outline)),
                validator: (v) =>
                    v != _password.text ? 'Konfirmasi tidak sama' : null,
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _loading ? null : _reset,
                child: const Text('Reset Password'),
              ),
            ],
            TextButton(
              onPressed: () => context.go('/login'),
              child: const Text('← Kembali ke halaman masuk'),
            ),
          ],
        ),
      ),
    );
  }
}

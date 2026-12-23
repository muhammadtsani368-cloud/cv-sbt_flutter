import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../shell.dart';

/// Pengaturan aplikasi admin: key/value, password, sesi.
class AdminSettingsPage extends StatefulWidget {
  const AdminSettingsPage({super.key});

  @override
  State<AdminSettingsPage> createState() => _AdminSettingsPageState();
}

class _AdminSettingsPageState extends State<AdminSettingsPage> {
  List<String> _keys = [];
  List<TextEditingController> _values = [];
  bool _loading = true;

  // Ubah password
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _savingPw = false;
  bool _closingSession = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _values) {
      c.dispose();
    }
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await api.get('/api/admin/settings');
      if (!mounted) return;
      final settings = (res['settings'] as Map<String, dynamic>?)
          ?? <String, dynamic>{};
      for (final c in _values) {
        c.dispose();
      }
      _keys = settings.keys.toList()..sort();
      _values = [
        for (final k in _keys)
          TextEditingController(text: '${settings[k] ?? ''}'),
      ];
      setState(() => _loading = false);
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showApiError(context, e);
      }
    }
  }

  Future<void> _saveSetting(int index) async {
    final key = _keys[index];
    final value = _values[index].text;
    try {
      final res = await api.post('/api/admin/settings', {
        'key': key,
        'value': value,
      });
      if (!mounted) return;
      if (res['success'] == true) {
        showSuccess(context, 'Pengaturan "$key" disimpan.');
        _load();
      } else {
        showApiError(context, ApiException('Pengaturan gagal disimpan.'));
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _addSetting() async {
    final key = TextEditingController();
    final value = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Tambah Pengaturan'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: key,
                decoration: const InputDecoration(
                  labelText: 'Key (kunci) *',
                  hintText: 'cth. company_phone',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: value,
                decoration: const InputDecoration(
                  labelText: 'Value (nilai) *',
                ),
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
              if (key.text.trim().isEmpty) {
                showApiError(c, ApiException('Kunci wajib diisi.'));
                return;
              }
              try {
                final res = await api.post('/api/admin/settings', {
                  'key': key.text.trim(),
                  'value': value.text,
                });
                if (c.mounted) Navigator.pop(c, res['success'] == true);
              } catch (e) {
                if (c.mounted) showApiError(c, e);
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    key.dispose();
    value.dispose();
    if (saved == true && mounted) {
      showSuccess(context, 'Pengaturan ditambahkan.');
      _load();
    }
  }

  Future<void> _changePassword() async {
    if (_current.text.isEmpty) {
      showApiError(context, ApiException('Password lama wajib diisi.'));
      return;
    }
    if (_new.text.length < 8) {
      showApiError(context, ApiException('Password baru minimal 8 karakter.'));
      return;
    }
    if (_new.text != _confirm.text) {
      showApiError(context,
          ApiException('Konfirmasi password baru tidak sama.'));
      return;
    }

    setState(() => _savingPw = true);
    try {
      final res = await api.post('/api/admin/settings/change-password', {
        'current_password': _current.text,
        'new_password': _new.text,
      });
      if (!mounted) return;
      final ok = res['success'] == true;
      final message = '${res['message'] ?? ''}';
      if (ok) {
        showSuccess(context,
            message.isNotEmpty ? message : 'Kata sandi berhasil diubah.');
        _current.clear();
        _new.clear();
        _confirm.clear();
      } else {
        showApiError(context,
            ApiException(message.isNotEmpty ? message : 'Gagal mengubah kata sandi.'));
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _savingPw = false);
    }
  }

  Future<void> _closeSession() async {
    setState(() => _closingSession = true);
    try {
      final res = await api.post('/api/admin/settings/close-session');
      if (!mounted) return;
      final message = '${res['message'] ?? ''}';
      showSuccess(
        context,
        message.isNotEmpty
            ? message
            : 'Sesi aplikasi web lama telah ditutup. Token JWT yang sedang '
                'digunakan tetap berlaku sampai kedaluwarsa.',
      );
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _closingSession = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Pengaturan Admin',
      current: 'settings',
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
      maxWidth: 900,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ================= PENGATURAN AKUN =================
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Pengaturan Akun',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                      TextButton.icon(
                        onPressed: _addSetting,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Tambah Pengaturan'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Simpan nilai per kunci. Endpoint ini tidak menyediakan '
                    'hapus, jadi ubah nilai menjadi kosong bila tidak dipakai.',
                    style: TextStyle(
                        fontSize: 12.5, color: Colors.blueGrey.shade600),
                  ),
                  const SizedBox(height: 12),
                  if (_keys.isEmpty)
                    Text('Belum ada pengaturan.',
                        style: TextStyle(color: Colors.blueGrey.shade500))
                  else
                    Column(
                      children: [
                        for (var i = 0; i < _keys.length; i++) _settingRow(i),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // ================= UBAH KATA SANDI =================
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Ubah Kata Sandi Admin',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _current,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Kata Sandi Saat Ini *',
                      prefixIcon: Icon(Icons.lock_outline, size: 20),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _new,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Kata Sandi Baru *',
                      hintText: 'Minimal 8 karakter',
                      prefixIcon: Icon(Icons.key_outlined, size: 20),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _confirm,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Ulangi Kata Sandi Baru *',
                      prefixIcon: Icon(Icons.key_outlined, size: 20),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _savingPw ? null : _changePassword,
                    icon: _savingPw
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.save_outlined, size: 18),
                    label: const Text('Ubah Kata Sandi'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // ================= SESI =================
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Sesi',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Text(
                    'Menutup sesi aplikasi web lama Anda. Catatan: token JWT '
                    'yang digunakan aplikasi ini tetap berlaku sampai '
                    'kedaluwarsa, sehingga sesi yang sedang aktif tidak '
                    'keluar otomatis.',
                    style: TextStyle(
                        fontSize: 13, color: Colors.blueGrey.shade600),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.tonalIcon(
                      onPressed: _closingSession ? null : _closeSession,
                      icon: _closingSession
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.logout, size: 18),
                      label: const Text('Tutup Sesi Lain'),
                    ),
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

  Widget _settingRow(int index) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 220,
            child: Container(
              margin: const EdgeInsets.only(top: 4),
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFECEFF1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _keys[index],
                style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13,
                    fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _values[index],
              decoration: const InputDecoration(isDense: true),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonalIcon(
            onPressed: () => _saveSetting(index),
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text('Simpan'),
          ),
        ],
      ),
    );
  }
}

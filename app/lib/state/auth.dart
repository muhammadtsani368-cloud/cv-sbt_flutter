import 'package:flutter/foundation.dart';

import '../core/api.dart';

/// Status autentikasi aplikasi.
enum AuthStatus { loading, guest, authenticated }

/// State login/register/logout + sesi tersimpan (JWT).
class AuthState extends ChangeNotifier {
  AuthStatus status = AuthStatus.loading;
  Map<String, dynamic>? user;
  Map<String, dynamic>? profile;

  String? get token => api.token;
  String? get role => user?['user_type'] as String?;
  String? get name => user?['full_name'] as String?;
  bool get isAdmin => role == 'admin';
  bool get isCorporate => role == 'corporate';
  bool get isIndividual => role == 'individual';

  /// Path home berdasar role (untuk redirect router).
  String get homePath {
    switch (role) {
      case 'admin':
        return '/admin';
      case 'corporate':
        return '/dashboard';
      default:
        return '/dashboard';
    }
  }

  /// Muat sesi dari penyimpanan lokal saat app start.
  Future<void> bootstrap() async {
    await api.loadToken();
    if (api.token == null) {
      status = AuthStatus.guest;
      notifyListeners();
      return;
    }
    try {
      final res = await api.get('/api/auth/me');
      user = res['user'] as Map<String, dynamic>?;
      profile = res['profile'] as Map<String, dynamic>?;
      status = AuthStatus.authenticated;
    } on ApiException catch (e) {
      // Token expired/salah → buang.
      if (e.status == 401 || e.status == 403) {
        await api.setToken(null);
        user = null;
      }
      status = AuthStatus.guest;
    }
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    final res =
        await api.post('/api/auth/login', {'email': email, 'password': password});
    await _applySession(res);
  }

  Future<void> register(Map<String, dynamic> body) async {
    final res = await api.post('/api/auth/register', body);
    await _applySession(res);
  }

  Future<void> _applySession(Map<String, dynamic> res) async {
    await api.setToken(res['token'] as String?);
    user = res['user'] as Map<String, dynamic>?;
    // Ambil profil lengkap (register tidak mengembalikannya).
    try {
      final me = await api.get('/api/auth/me');
      profile = me['profile'] as Map<String, dynamic>?;
      user = me['user'] as Map<String, dynamic>? ?? user;
    } catch (_) {
      profile = null;
    }
    status = AuthStatus.authenticated;
    notifyListeners();
  }

  Future<void> logout() async {
    await api.setToken(null);
    user = null;
    profile = null;
    status = AuthStatus.guest;
    notifyListeners();
  }

  /// Perbarui profil lokal setelah simpan profil.
  void applyProfile(Map<String, dynamic> newUser, Map<String, dynamic>? newProfile) {
    user = newUser;
    profile = newProfile;
    notifyListeners();
  }

  /// Muat ulang dari /api/auth/me (setelah admin mengubah sesuatu).
  Future<void> refresh() async {
    try {
      final res = await api.get('/api/auth/me');
      user = res['user'] as Map<String, dynamic>?;
      profile = res['profile'] as Map<String, dynamic>?;
      notifyListeners();
    } catch (_) {}
  }
}

import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:mysql1/mysql1.dart';

/// Database dengan connection pool sederhana + transaksi.
///
/// - `Db.pool(...)`                  → mode pool (request normal)
/// - `db.transaction((tx) async {...})` → koneksi khusus + BEGIN/COMMIT/ROLLBACK
///
/// mysql1 0.22 tidak menyediakan pool, jadi pool kecil dibuat di sini:
/// koneksi idle di-cache, koneksi rusak dihancurkan dan diganti baru,
/// koneksi yang sedang dipakai menunggu (queue) jika sudah mencapai batas.
class Db {
  ConnectionSettings? _settings;
  int _max = 0;
  int _open = 0;
  final Queue<MySqlConnection> _idle = Queue<MySqlConnection>();
  final Queue<Completer<MySqlConnection>> _waiters =
      Queue<Completer<MySqlConnection>>();
  MySqlConnection? _txConn; // non-null = mode transaksi (kunci satu koneksi)

  Db.pool({
    required String host,
    required int port,
    required String user,
    required String password,
    required String db,
    int maxConnections = 10,
    Duration timeout = const Duration(seconds: 15),
  }) {
    _settings = ConnectionSettings(
      host: host,
      port: port,
      user: user,
      // Password kosong HARUS null — mysql1 tetap mengirim auth response
      // untuk string kosong, dan MySQL menolaknya (1045).
      password: password.isEmpty ? null : password,
      db: db,
      timeout: timeout,
    );
    _max = maxConnections;
  }

  /// Koneksi tunggal yang dipakai di dalam transaksi.
  Db._(this._txConn);

  // ---------------------------------------------------------------- query

  Future<Result> query(String sql, [List<Object?>? params]) {
    return _run((c) => c.query(sql, params));
  }

  /// Insert/update/delete — kembalikan insertId untuk INSERT (jika ada),
  /// atau affectedRows untuk UPDATE/DELETE.
  ///
  /// Catatan: mysql1 mengisi `insertId = 0` (bukan null) untuk UPDATE,
  /// jadi tidak boleh dipakai langsung dengan `??`.
  Future<int> execute(String sql, [List<Object?>? params]) async {
    final r = await query(sql, params);
    final insertId = r.insertId;
    if (insertId != null && insertId > 0) return insertId;
    return r.affectedRows;
  }

  Future<Row?> queryOne(String sql, [List<Object?>? params]) async {
    final rows = await query(sql, params);
    if (rows.isEmpty) return null;
    return rows.first;
  }

  // ------------------------------------------------------------ transaksi

  Future<T> transaction<T>(Future<T> Function(Db tx) fn) async {
    final existing = _txConn;
    if (existing != null) return fn(this); // nested → koneksi yang sama

    final conn = await _acquire();
    final tx = Db._(conn);
    var destroyed = false;
    try {
      await conn.query('BEGIN');
      final result = await fn(tx);
      await conn.query('COMMIT');
      return result;
    } catch (e) {
      try {
        await conn.query('ROLLBACK');
      } catch (_) {
        // abaikan — koneksi mungkin sudah mati
      }
      if (_isConnectionError(e)) {
        destroyed = true;
        await _destroy(conn);
      }
      rethrow;
    } finally {
      if (!destroyed) _release(conn);
    }
  }

  Future<void> close() async {
    final tx = _txConn;
    if (tx != null) {
      try {
        await tx.close();
      } catch (_) {}
      return;
    }
    while (_idle.isNotEmpty) {
      final c = _idle.removeFirst();
      _open--;
      try {
        await c.close();
      } catch (_) {}
    }
    _settings = null;
  }

  // ---------------------------------------------------------------- pool

  Future<T> _run<T>(
    Future<T> Function(MySqlConnection conn) op, {
    bool retried = false,
  }) async {
    final tx = _txConn;
    if (tx != null) return op(tx); // mode transaksi: langsung

    final conn = await _acquire();
    var destroyed = false;
    try {
      final result = await op(conn);
      return result;
    } catch (e) {
      if (_isConnectionError(e)) {
        destroyed = true;
        await _destroy(conn);
        if (!retried) {
          // Koneksi rusak → coba sekali lagi dengan koneksi baru.
          return _run(op, retried: true);
        }
      }
      rethrow;
    } finally {
      if (!destroyed) _release(conn);
    }
  }

  Future<MySqlConnection> _acquire() async {
    // Pakai koneksi idle yang masih hidup.
    while (_idle.isNotEmpty) {
      final c = _idle.removeFirst();
      return c;
    }
    if (_open < _max) {
      _open++;
      try {
        return await MySqlConnection.connect(_settings!);
      } catch (e) {
        _open--;
        rethrow;
      }
    }
    // Batas tercapai → antre.
    final waiter = Completer<MySqlConnection>();
    _waiters.add(waiter);
    return waiter.future;
  }

  void _release(MySqlConnection conn) {
    if (_waiters.isNotEmpty) {
      _waiters.removeFirst().complete(conn);
      return;
    }
    _idle.add(conn);
  }

  Future<void> _destroy(MySqlConnection conn) async {
    try {
      await conn.close();
    } catch (_) {}
    _open--;
    _wakeWaiters();
  }

  /// Kapasitas kosong → buatkan koneksi baru untuk yang menunggu.
  void _wakeWaiters() {
    while (_waiters.isNotEmpty && _open < _max) {
      final waiter = _waiters.removeFirst();
      _open++;
      MySqlConnection.connect(_settings!).then((c) {
        waiter.complete(c);
      }).catchError((Object e, StackTrace st) {
        _open--;
        waiter.completeError(e, st);
        _wakeWaiters();
      });
    }
  }

  bool _isConnectionError(Object e) {
    if (e is StateError) return true; // socket sudah tertutup
    if (e is SocketException) return true;
    if (e is MySqlException) {
      // 2002/2006/2013 = server hilang / koneksi putus
      return e.errorNumber == 2002 ||
          e.errorNumber == 2006 ||
          e.errorNumber == 2013;
    }
    return false;
  }
}

/// Alias baris hasil query (mysql1 menyebutnya ResultRow).
typedef Row = ResultRow;

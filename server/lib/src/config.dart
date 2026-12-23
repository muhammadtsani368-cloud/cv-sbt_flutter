import 'dart:io';

/// Konfigurasi server — semua nilai bisa di-override lewat environment variable.
class AppConfig {
  final String dbHost;
  final int dbPort;
  final String dbUser;
  final String dbPass;
  final String dbName;
  final String jwtSecret;
  final Duration jwtExpiry;
  final int port;
  final bool debug;
  final String uploadsDir;

  /// Folder `public/` aplikasi PHP lama — sumber gambar produk & upload lama.
  final String publicDir;

  const AppConfig({
    required this.dbHost,
    required this.dbPort,
    required this.dbUser,
    required this.dbPass,
    required this.dbName,
    required this.jwtSecret,
    required this.jwtExpiry,
    required this.port,
    required this.debug,
    required this.uploadsDir,
    required this.publicDir,
  });

  factory AppConfig.fromEnv() {
    final env = Platform.environment;
    final publicDir = env['PUBLIC_DIR'] ?? '../../cv-sbt-app/public';
    return AppConfig(
      dbHost: env['DB_HOST'] ?? '127.0.0.1',
      dbPort: int.parse(env['DB_PORT'] ?? '3306'),
      dbUser: env['DB_USER'] ?? 'root',
      dbPass: env['DB_PASS'] ?? '',
      dbName: env['DB_NAME'] ?? 'cv_sbt',
      jwtSecret: env['JWT_SECRET'] ?? 'cv-sbt-dev-secret-ganti-di-produksi',
      jwtExpiry: Duration(days: int.parse(env['JWT_DAYS'] ?? '7')),
      port: int.parse(env['PORT'] ?? '8081'),
      debug: (env['DEBUG'] ?? 'true') == 'true',
      // Upload baru ditulis ke folder yang sama dengan PHP lama supaya
      // file lama & baru bisa disajikan satu jalur (/writable/uploads/...).
      uploadsDir: env['UPLOADS_DIR'] ?? '$publicDir/writable/uploads',
      publicDir: publicDir,
    );
  }
}

import 'config.dart';
import 'db.dart';

/// Service locator sederhana — diisi saat server boot di `bin/server.dart`.
class App {
  static late AppConfig config;
  static late Db db;
}

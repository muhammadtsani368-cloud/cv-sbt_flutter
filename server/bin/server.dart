import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart';
import 'package:shelf_cors_headers/shelf_cors_headers.dart';

import 'package:server/src/app.dart';
import 'package:server/src/config.dart';
import 'package:server/src/db.dart';
import 'package:server/src/http.dart';
import 'package:server/src/router.dart';

Future<void> main(List<String> args) async {
  App.config = AppConfig.fromEnv();
  App.db = Db.pool(
    host: App.config.dbHost,
    port: App.config.dbPort,
    user: App.config.dbUser,
    password: App.config.dbPass,
    db: App.config.dbName,
  );

  // Pastikan database bisa diakses sebelum menerima traffic.
  try {
    await App.db.queryOne('SELECT 1 AS ok');
  } catch (e) {
    stderr.writeln('Gagal terhubung ke MySQL ${App.config.dbName} '
        '@${App.config.dbHost}:${App.config.dbPort} — $e');
    stderr.writeln('Nyalakan MySQL (Laragon) lalu coba lagi.');
    exit(1);
  }

  // Folder upload untuk bukti bayar / dokumen PO.
  await Directory(App.config.uploadsDir).create(recursive: true);

  final handler = Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(corsHeaders())
      .addMiddleware(handleErrors(debug: App.config.debug))
      .addHandler(buildRouter().call);

  final server = await serve(handler, InternetAddress.anyIPv4, App.config.port);
  print('API CV SBT aktif → http://localhost:${server.port}');
  print('Database            → ${App.config.dbName} @${App.config.dbHost}');
  print('Mode debug          → ${App.config.debug}');
}

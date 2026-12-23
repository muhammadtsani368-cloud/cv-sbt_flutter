// Smoke test sederhana: pastikan widget root bisa dibangun tanpa error.
//
// Catatan: test ini tidak menjalankan alur login (butuh mock API/backend).
// Tambahkan test integrasi terpisah bila diperlukan.

import 'package:flutter_test/flutter_test.dart';

import 'package:cv_sbt_app/main.dart';
import 'package:cv_sbt_app/router.dart';

void main() {
  testWidgets('app root membangun tanpa error', (WidgetTester tester) async {
    await tester.pumpWidget(const AppProviders(child: CvSbtApp()));

    // Beri satu frame pertama untuk splash/router membangun.
    await tester.pump();
  });
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'router.dart';
import 'state/auth.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AppProviders(child: CvSbtApp()));
}

class CvSbtApp extends StatefulWidget {
  const CvSbtApp({super.key});

  @override
  State<CvSbtApp> createState() => _CvSbtAppState();
}

class _CvSbtAppState extends State<CvSbtApp> {
  late final AuthState _auth;
  late final router = buildRouter(_auth);

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthState>();
    _auth.bootstrap();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'CV SBT',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      routerConfig: router,
    );
  }
}

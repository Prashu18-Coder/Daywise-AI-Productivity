import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_page.dart';
import 'config.dart';
import 'shell.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: Config.supabaseUrl, publishableKey: Config.supabaseAnonKey);
  runApp(const ProviderScope(child: DaywiseApp()));
}

class DaywiseApp extends StatelessWidget {
  const DaywiseApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Daywise',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const AuthGate(),
      );
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final StreamSubscription<AuthState> _sub;
  bool _recovering = false;

  @override
  void initState() {
    super.initState();
    _sub = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      setState(() {
        if (state.event == AuthChangeEvent.passwordRecovery) _recovering = true;
      });
    }, onError: (Object _) {}); // AuthPage shows the message
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Supabase.instance.client.auth.currentSession == null) return const AuthPage();
    if (_recovering) return NewPasswordPage(onDone: () => setState(() => _recovering = false));
    return const Shell();
  }
}

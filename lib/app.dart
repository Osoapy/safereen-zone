import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'firebase_config.dart';
import 'screens/auth_page.dart';
import 'screens/firebase_setup_page.dart';
import 'screens/main_shell.dart';
import 'theme/app_theme.dart';
import 'widgets/motion.dart';

class SafereenApp extends StatelessWidget {
  const SafereenApp({super.key, this.firebaseError});

  final Object? firebaseError;

  @override
  Widget build(BuildContext context) {
    return ThemedApp(
      builder: (context, theme) => MaterialApp(
        title: 'Safereen Zone',
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: _home(),
      ),
    );
  }

  Widget _home() {
    if (!FirebaseConfig.isConfigured || firebaseError != null) {
      return FirebaseSetupPage(error: firebaseError);
    }
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        final waiting = snapshot.connectionState == ConnectionState.waiting;
        return FadeSwitch(
          state: waiting,
          child: waiting
              ? const Scaffold(body: Center(child: CircularProgressIndicator()))
              : snapshot.data == null
              ? const AuthPage()
              : const MainShell(),
        );
      },
    );
  }
}

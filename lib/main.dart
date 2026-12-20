import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'firebase_config.dart';
import 'keyboard/keyboard_settings_page.dart';
import 'launcher/launcher_home.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  Object? firebaseError;
  if (FirebaseConfig.isConfigured) {
    try {
      await Firebase.initializeApp(options: FirebaseConfig.currentPlatform);
      if (kIsWeb) {
        await FirebaseAuth.instance.setPersistence(Persistence.LOCAL);
      }
    } catch (error) {
      firebaseError = error;
    }
  }

  runApp(SafereenApp(firebaseError: firebaseError));
}

/// Ponto de entrada da tela inicial (LauncherActivity). Não usa Firebase.
@pragma('vm:entry-point')
void launcherMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const LauncherApp());
}

/// Configurações do teclado, abertas pela engrenagem do teclado. Sem Firebase.
@pragma('vm:entry-point')
void keyboardSettingsMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MaterialApp(
      title: 'Teclado',
      debugShowCheckedModeBanner: false,
      theme: safereenTheme(),
      home: const KeyboardSettingsPage(standalone: true),
    ),
  );
}

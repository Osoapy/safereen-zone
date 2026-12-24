import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'firebase_config.dart';
import 'keyboard/keyboard_settings_page.dart';
import 'launcher/launcher_home.dart';
import 'services/account_cache.dart';
import 'services/local_store.dart';
import 'theme/app_motion.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  AppBinding.ensureInitialized();

  await _loadLocal();
  Object? firebaseError;
  if (FirebaseConfig.isConfigured) {
    try {
      await Firebase.initializeApp(options: FirebaseConfig.currentPlatform);
      await AccountCache.clearIfPending();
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
Future<void> launcherMain() async {
  AppBinding.ensureInitialized();
  await _loadLocal();
  runApp(const LauncherApp());
}

/// Configurações do teclado, abertas pela engrenagem do teclado. Sem Firebase.
@pragma('vm:entry-point')
Future<void> keyboardSettingsMain() async {
  AppBinding.ensureInitialized();
  await _loadLocal();
  runApp(
    ThemedApp(
      builder: (context, theme) => MaterialApp(
        title: 'Teclado',
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: const KeyboardSettingsPage(standalone: true),
      ),
    ),
  );
}

Future<void> _loadLocal() async {
  await LocalStore.load();
  AppTheme.load();
  AppMotion.load();
}

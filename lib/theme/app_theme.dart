import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/local_store.dart';
import 'app_colors.dart';

/// Claro, escuro ou igual ao aparelho. Vale para este aparelho.
abstract final class AppTheme {
  static const _key = 'theme';

  static final mode = ValueNotifier<ThemeMode>(ThemeMode.system);

  static void load() {
    final saved = LocalStore.get<String>(_key);
    mode.value = ThemeMode.values.firstWhere(
      (value) => value.name == saved,
      orElse: () => ThemeMode.system,
    );
  }

  static Future<void> set(ThemeMode value) {
    mode.value = value;
    return LocalStore.set(_key, value.name);
  }
}

/// Aplica o tema a tudo o que está em [builder], inclusive ao que já está
/// aberto quando ele muda.
class ThemedApp extends StatefulWidget {
  const ThemedApp({super.key, required this.builder});

  final Widget Function(BuildContext context, ThemeData theme) builder;

  @override
  State<ThemedApp> createState() => _ThemedAppState();
}

class _ThemedAppState extends State<ThemedApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppTheme.mode.addListener(_update);
    AppColors.dark = _dark;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppTheme.mode.removeListener(_update);
    super.dispose();
  }

  bool get _dark => switch (AppTheme.mode.value) {
    ThemeMode.dark => true,
    ThemeMode.light => false,
    ThemeMode.system =>
      WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark,
  };

  @override
  void didChangePlatformBrightness() => _update();

  void _update() {
    if (!mounted || AppColors.dark == _dark) return;
    AppColors.dark = _dark;
    setState(() {});
    // As telas leem AppColors direto, então as já abertas também precisam se
    // redesenhar (as `const` não mudariam sozinhas).
    void rebuild(Element element) {
      element.markNeedsBuild();
      element.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, safereenTheme());
}

/// Tema do app (também usado pelas telas de configuração do launcher).
ThemeData safereenTheme() {
  final brightness = AppColors.dark ? Brightness.dark : Brightness.light;
  final colorScheme = ColorScheme.fromSeed(
    seedColor: AppColors.orange,
    brightness: brightness,
    surface: AppColors.cream,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: AppColors.cream,
    textTheme: GoogleFonts.fredokaTextTheme(
      ThemeData(brightness: brightness).textTheme,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.field,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: AppColors.sand),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
    ),
    // Voltar arrastando só volta, sem mostrar a tela anterior encolhida.
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: ZoomPageTransitionsBuilder()},
    ),
    hoverColor: AppColors.purple.withValues(alpha: .08),
    focusColor: AppColors.purple.withValues(alpha: .12),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
  );
}

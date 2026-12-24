import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../services/local_store.dart';

/// Liga e desliga as animações do app. Vale para este aparelho.
abstract final class AppMotion {
  static const _key = 'animations';

  /// Escolha nas configurações.
  static final enabled = ValueNotifier<bool>(true);

  /// Desligadas aqui ou no "remover animações" do sistema.
  static bool get off => SemanticsBinding.instance.disableAnimations;

  static void load() => enabled.value = LocalStore.get<bool>(_key) ?? true;

  static Future<void> set(bool value) {
    enabled.value = value;
    return LocalStore.set(_key, value);
  }
}

/// Com as animações desligadas, faz o Flutter agir como no "remover animações"
/// do sistema: trocas de tela, diálogos e o resto passam quase na hora.
class AppBinding extends WidgetsFlutterBinding {
  static bool _created = false;

  static void ensureInitialized() {
    if (_created) return;
    _created = true;
    AppBinding();
  }

  @override
  bool get disableAnimations =>
      !AppMotion.enabled.value || super.disableAnimations;
}

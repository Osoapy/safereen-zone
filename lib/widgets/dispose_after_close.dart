import 'package:flutter/widgets.dart';

extension DisposeAfterClose on TextEditingController {
  /// Descarta o controlador quando a janela que o usava já sumiu da tela.
  ///
  /// `showDialog` e `showModalBottomSheet` devolvem o resultado antes da
  /// animação de saída, e nela o campo de texto ainda é desenhado.
  void disposeAfterClose() =>
      Future<void>.delayed(const Duration(milliseconds: 450), dispose);
}

import 'package:flutter/material.dart';

/// Aviso que o usuário precisa ver: algo falhou ou falta uma ação dele.
///
/// Ações que deram certo não avisam nada: a própria tela já mostra a mudança.
Future<void> showNotice(BuildContext context, String text) async {
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      content: Text(text),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Entendi'),
        ),
      ],
    ),
  );
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/deleted_tree.dart';
import 'notice.dart';

/// Barra com "Desfazer" por alguns segundos.
void showUndo(
  ScaffoldMessengerState messenger,
  String text,
  Future<void> Function() onUndo,
) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
        persist: false,
        action: SnackBarAction(
          label: 'Desfazer',
          onPressed: () async {
            try {
              await onUndo();
            } catch (error) {
              if (messenger.mounted) {
                await showNotice(
                  messenger.context,
                  'Não foi possível desfazer: $error',
                );
              }
            }
          },
        ),
      ),
    );
}

/// Apaga os documentos (e o que há dentro deles) e oferece "Desfazer".
/// [onUndo] refaz o que não é do Firestore, como reagendar um alarme.
Future<void> deleteWithUndo(
  BuildContext context,
  Iterable<DocumentSnapshot<Map<String, dynamic>>> documents,
  String text, {
  Future<void> Function()? onUndo,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final tree = await DeletedTree.capture(documents);
  await tree.delete();
  if (!messenger.mounted) return;
  showUndo(messenger, text, () async {
    await tree.restore();
    await onUndo?.call();
  });
}

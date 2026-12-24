import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'offline_write.dart';

abstract final class UserPreferences {
  static DocumentReference<Map<String, dynamic>> get reference =>
      FirebaseFirestore.instance
          .collection('users')
          .doc(FirebaseAuth.instance.currentUser!.uid)
          .collection('settings')
          .doc('preferences');

  static Stream<DocumentSnapshot<Map<String, dynamic>>> get stream =>
      reference.snapshots();

  static bool value(
    Map<String, dynamic>? data,
    String key, {
    bool fallback = true,
  }) => data?[key] as bool? ?? fallback;

  static Future<void> set(String key, bool value) => reference.set({
    key: value,
    'updatedAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true)).orQueued();

  static Future<bool> confirmDelete(BuildContext context, String item) async {
    final data = (await reference.get()).data();
    if (!value(data, 'confirmDelete')) return true;
    if (!context.mounted) return false;
    var dontAskAgain = false;
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              icon: Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: .12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.delete_outline_rounded,
                  color: Colors.redAccent,
                  size: 30,
                ),
              ),
              title: Text('Excluir $item?'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Você ainda pode desfazer logo em seguida.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  CheckboxListTile(
                    value: dontAskAgain,
                    onChanged: (value) =>
                        setDialogState(() => dontAskAgain = value ?? false),
                    title: const Text(
                      'Não perguntar novamente',
                      style: TextStyle(fontSize: 14),
                    ),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.redAccent,
                  ),
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Excluir'),
                ),
              ],
            ),
          ),
        ) ??
        false;
    if (confirmed && dontAskAgain) await set('confirmDelete', false);
    return confirmed;
  }
}

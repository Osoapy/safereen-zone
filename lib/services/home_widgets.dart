import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../notes/note.dart';
import '../screens/counter_page.dart';
import 'offline_write.dart';
import 'task_reminders.dart';

/// Widgets da tela inicial do Android (tarefas, contadores e notas).
///
/// O widget não fala com o Firestore: mostra a última cópia enviada pelo app,
/// e o que é tocado nele entra numa fila que o app passa para a conta.
abstract final class HomeWidgets {
  static const _channel = MethodChannel('safereen/system');
  static const _limit = 40;

  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  static Future<void> _running = Future.value();

  /// Passa a fila para a conta e atualiza os widgets. Uma vez por vez: a fila
  /// não pode ser contada em dobro.
  ///
  /// [fromCache] evita ler tudo do servidor a cada saída do app.
  static Future<void> sync(
    DocumentReference<Map<String, dynamic>> account, {
    bool fromCache = false,
  }) => isSupported
      ? _running = _running.then((_) => _sync(account, fromCache))
      : Future.value();

  static Future<void> _sync(
    DocumentReference<Map<String, dynamic>> account,
    bool fromCache,
  ) async {
    try {
      final queue = await _channel.invokeListMethod<String>('widgetQueue');
      if (queue != null && queue.isNotEmpty) {
        await applyQueue(account, queue);
        await _channel.invokeMethod('widgetQueueDone', {'count': queue.length});
      }
      await _channel.invokeMethod('widgetData', {
        'data': jsonEncode(await collect(account, fromCache: fromCache)),
      });
    } catch (error) {
      debugPrint('Falha ao atualizar os widgets: $error');
    }
  }

  static Future<void> clear() async {
    if (!isSupported) return;
    await _channel.invokeMethod('widgetClear');
  }

  @visibleForTesting
  static Future<void> applyQueue(
    DocumentReference<Map<String, dynamic>> account,
    List<String> queue,
  ) async {
    for (final line in queue) {
      final item = jsonDecode(line) as Map<String, dynamic>;
      final id = item['id'] as String;
      try {
        switch (item['type']) {
          case 'task':
            final task = account.collection('tasks').doc(id);
            final data = (await task.get()).data();
            if (data == null) continue;
            await task.update({
              'done': true,
              'updatedAt': FieldValue.serverTimestamp(),
            }).orQueued();
            final reminder = data['reminderId'] as int?;
            final repeats = (data['reminderDays'] as List?)?.isNotEmpty;
            if (reminder != null && repeats != true) {
              await TaskReminders.cancel(reminder);
            }
          case 'counter':
            await changeCounter(
              account.collection('counters').doc(id),
              (item['amount'] as num).toInt(),
              DateTime.fromMillisecondsSinceEpoch((item['at'] as num).toInt()),
            );
        }
      } on FirebaseException catch (error) {
        // Apagado em outro aparelho: segue com o resto da fila.
        debugPrint('Toque do widget ignorado: $error');
      }
    }
  }

  @visibleForTesting
  static Future<Map<String, Object?>> collect(
    DocumentReference<Map<String, dynamic>> account, {
    bool fromCache = false,
  }) async {
    final from = GetOptions(
      source: fromCache ? Source.cache : Source.serverAndCache,
    );
    final tasks = (await account.collection('tasks').get(from)).docs.where(
      (doc) => doc.data()['done'] != true,
    );
    final ordered = tasks.toList()
      ..sort(
        (a, b) => ((a.data()['position'] as num?) ?? 1e12).compareTo(
          (b.data()['position'] as num?) ?? 1e12,
        ),
      );
    final counters = (await account.collection('counters').get(from)).docs;
    final notes =
        (await account.collection('notes').get(from)).docs
            .map(Note.fromDoc)
            .where((note) => !note.trashed && !note.archived)
            .toList()
          ..sort((a, b) {
            if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
            final now = DateTime.now();
            return (b.updatedAt ?? now).compareTo(a.updatedAt ?? now);
          });
    String short(String text) =>
        text.length <= 160 ? text : '${text.substring(0, 160)}…';
    return {
      'tasks': [
        for (final task in ordered.take(_limit))
          {'id': task.id, 'title': task.data()['title'] ?? ''},
      ],
      'counters': [
        for (final counter in counters.take(_limit))
          {
            'id': counter.id,
            'title': counter.data()['name'] ?? '',
            'value': (counter.data()['value'] as num?)?.toInt() ?? 0,
            'step': (counter.data()['step'] as num?)?.toInt() ?? 1,
            'locked': counter.data()['locked'] == true,
          },
      ],
      'notes': [
        for (final note in notes.take(_limit))
          {
            'id': note.id,
            'title': short(note.headline),
            'text': note.title.isEmpty ? '' : short(note.body),
          },
      ],
    };
  }
}

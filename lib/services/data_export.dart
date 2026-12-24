import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'account_data.dart';

/// Listas que também saem em CSV, com o nome na tela.
const csvCollections = {
  'tasks': 'Tarefas',
  'notes': 'Notas',
  'journalEntries': 'Diário',
  'counters': 'Contadores',
  'alarms': 'Alarmes',
  'focus': 'Foco',
};

/// Cópia dos dados da conta para guardar ou abrir em planilha.
abstract final class DataExport {
  /// Tudo, inclusive cartas, fotos e áudios (em base64).
  static Future<Uint8List> json(
    DocumentReference<Map<String, dynamic>> account,
  ) async {
    final data = <String, Object?>{
      'perfil': _plain((await account.get()).data()),
    };
    for (final name in AccountData.collections) {
      final docs = await _read(account.collection(name));
      if (docs.isNotEmpty) data[name] = docs;
    }
    const encoder = JsonEncoder.withIndent('  ');
    return utf8.encode(encoder.convert(data));
  }

  static Future<List<Map<String, Object?>>> _read(
    CollectionReference<Map<String, dynamic>> collection,
  ) async {
    final result = <Map<String, Object?>>[];
    for (final doc in (await collection.get()).docs) {
      final item = <String, Object?>{
        'id': doc.id,
        ..._plain(doc.data())! as Map<String, Object?>,
      };
      for (final child
          in AccountData.children[collection.id] ?? const <String>[]) {
        final docs = await _read(doc.reference.collection(child));
        if (docs.isNotEmpty) item[child] = docs;
      }
      result.add(item);
    }
    return result;
  }

  static Object? _plain(Object? value) => switch (value) {
    Timestamp() => value.toDate().toIso8601String(),
    DateTime() => value.toIso8601String(),
    Blob() => base64Encode(value.bytes),
    Map() => <String, Object?>{
      for (final entry in value.entries) '${entry.key}': _plain(entry.value),
    },
    List() => [for (final item in value) _plain(item)],
    null || String() || num() || bool() => value,
    _ => '$value',
  };

  /// Uma lista só, com ";" e BOM: abre direto no Excel em português.
  static Future<Uint8List> csv(
    DocumentReference<Map<String, dynamic>> account,
    String collection,
  ) async {
    final docs = (await account.collection(collection).get()).docs;
    final rows = [
      for (final doc in docs)
        {'id': doc.id, ..._plain(doc.data())! as Map<String, Object?>}
          ..remove('thumb')
          ..remove('styles'),
    ];
    final columns = {for (final row in rows) ...row.keys}.toList();
    return utf8.encode(
      '\uFEFF${[columns.map(_cell).join(';'), for (final row in rows) columns.map((name) => _cell(row[name])).join(';')].join('\r\n')}',
    );
  }

  static String _cell(Object? value) {
    var text = switch (value) {
      null => '',
      bool() => value ? 'sim' : 'não',
      Map() || List() => jsonEncode(value),
      _ => '$value',
    };
    // Texto que a planilha leria como fórmula.
    if (value is String && RegExp(r'^[=+\-@\t]').hasMatch(text)) {
      text = "'$text";
    }
    return RegExp(r'[;"\r\n]').hasMatch(text)
        ? '"${text.replaceAll('"', '""')}"'
        : text;
  }
}

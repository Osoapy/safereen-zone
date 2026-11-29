import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';

/// Imagens e áudios vão para o Firestore como texto base64 (comprimidos
/// antes). Leituras aceitam também o formato antigo (Blob).
abstract final class MediaCodec {
  /// Limite seguro por campo (documento do Firestore tem no máximo 1 MiB).
  static const maxStringLength = 900 * 1024;

  static String encode(Uint8List bytes) => base64Encode(bytes);

  static Uint8List? decode(Object? value) {
    if (value is String && value.isNotEmpty) {
      try {
        return base64Decode(value);
      } on FormatException {
        return null;
      }
    }
    if (value is Blob) return value.bytes;
    return null;
  }

  /// Escolhe uma imagem já comprimida (JPEG ~800 px, qualidade 60) e devolve
  /// a string base64, ou null se cancelou. Lança [StateError] se ficar grande.
  static Future<String?> pickImage(ImageSource source) async {
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 60,
    );
    if (picked == null) return null;
    final encoded = encode(await picked.readAsBytes());
    if (encoded.length > maxStringLength) {
      throw StateError('Imagem grande demais, tente outra.');
    }
    return encoded;
  }
}

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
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

  /// Maior lado da miniatura das listas.
  static const thumbSize = 320;

  /// Miniatura JPEG, feita fora da thread da interface. Se o formato não puder
  /// ser lido, devolve a própria imagem.
  static Future<Uint8List> thumbnail(Uint8List bytes) =>
      compute(_thumbnail, bytes);

  static Uint8List _thumbnail(Uint8List bytes) {
    img.Image? decoded;
    try {
      decoded = img.decodeImage(bytes);
    } catch (_) {
      // Arquivo corrompido ou formato desconhecido.
    }
    if (decoded == null) return bytes;
    final upright = img.bakeOrientation(decoded);
    final wide = upright.width >= upright.height;
    final small = (wide ? upright.width : upright.height) <= thumbSize
        ? upright
        : img.copyResize(
            upright,
            width: wide ? thumbSize : null,
            height: wide ? null : thumbSize,
            interpolation: img.Interpolation.average,
          );
    final encoded = img.encodeJpg(small, quality: 70);
    return encoded.length < bytes.length ? encoded : bytes;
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

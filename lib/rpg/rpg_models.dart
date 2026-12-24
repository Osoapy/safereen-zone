import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/media_codec.dart';

/// Quem pode ver o módulo de RPG. A mesma regra está no Firestore
/// (firestore.rules), então esconder na interface não é a única barreira.
abstract final class RpgAccess {
  static const masterEmail = 'oosoapy@gmail.com';

  static bool isMaster(User? user) =>
      user?.email?.trim().toLowerCase() == masterEmail;
}

/// Ícones disponíveis para categorias (guardamos a chave, não o codepoint).
abstract final class RpgIcons {
  static const all = <String, IconData>{
    'person': Icons.person_rounded,
    'groups': Icons.groups_rounded,
    'map': Icons.map_rounded,
    'city': Icons.location_city_rounded,
    'castle': Icons.castle_rounded,
    'flag': Icons.flag_rounded,
    'shield': Icons.shield_rounded,
    'gem': Icons.diamond_rounded,
    'magic': Icons.auto_fix_high_rounded,
    'book': Icons.menu_book_rounded,
    'forest': Icons.forest_rounded,
    'mountain': Icons.landscape_rounded,
    'water': Icons.water_rounded,
    'ship': Icons.sailing_rounded,
    'fire': Icons.local_fire_department_rounded,
    'beast': Icons.pets_rounded,
    'danger': Icons.dangerous_rounded,
    'temple': Icons.temple_buddhist_rounded,
    'potion': Icons.science_rounded,
    'key': Icons.key_rounded,
    'shop': Icons.storefront_rounded,
    'music': Icons.music_note_rounded,
    'moon': Icons.nightlight_round,
    'star': Icons.star_rounded,
  };

  static IconData of(String? key) => all[key] ?? Icons.bookmark_rounded;
}

class Campaign {
  const Campaign({
    required this.id,
    required this.name,
    required this.description,
    this.updatedAt,
  });

  factory Campaign.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const {};
    return Campaign(
      id: doc.id,
      name: data['name'] as String? ?? 'Sem nome',
      description: data['description'] as String? ?? '',
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  final String id;
  final String name;
  final String description;
  final DateTime? updatedAt;
}

class RpgCategory {
  const RpgCategory({
    required this.id,
    required this.name,
    required this.icon,
    required this.order,
  });

  factory RpgCategory.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const {};
    return RpgCategory(
      id: doc.id,
      name: data['name'] as String? ?? 'Categoria',
      icon: data['icon'] as String? ?? 'person',
      order: (data['order'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String name;
  final String icon;
  final int order;

  IconData get iconData => RpgIcons.of(icon);

  static const defaults = [
    (name: 'NPCs', icon: 'person'),
    (name: 'Locais', icon: 'map'),
    (name: 'Cidades', icon: 'city'),
    (name: 'Facções', icon: 'flag'),
    (name: 'Itens', icon: 'gem'),
  ];
}

/// Uma ficha (NPC, local, item...) dentro de uma categoria.
class RpgEntry {
  const RpgEntry({
    required this.id,
    required this.name,
    required this.description,
    required this.age,
    required this.categoryId,
    required this.thumb,
    required this.hasVoice,
    required this.voiceMs,
  });

  factory RpgEntry.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const {};
    return RpgEntry(
      id: doc.id,
      name: data['name'] as String? ?? 'Sem nome',
      description: data['description'] as String? ?? '',
      age: data['age'] as String? ?? '',
      categoryId: data['categoryId'] as String?,
      // 'image' é o formato antigo, com a imagem inteira dentro da ficha.
      thumb: MediaCodec.decode(data['thumb'] ?? data['image']),
      hasVoice: data['hasVoice'] as bool? ?? false,
      voiceMs: (data['voiceMs'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String name;
  final String description;
  final String age;
  final String? categoryId;

  /// Miniatura para as listas; a imagem inteira fica em media/image.
  final Uint8List? thumb;
  final bool hasVoice;
  final int voiceMs;
}

/// Normaliza para busca: minúsculas e sem acentos.
String rpgFold(String value) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const to = 'aaaaaeeeeiiiiooooouuuucn';
  final lower = value.toLowerCase();
  final buffer = StringBuffer();
  for (final char in lower.split('')) {
    final index = from.indexOf(char);
    buffer.write(index >= 0 ? to[index] : char);
  }
  return buffer.toString().trim();
}

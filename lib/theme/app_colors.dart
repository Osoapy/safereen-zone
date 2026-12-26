import 'package:flutter/material.dart';

/// Cores do app. As neutras (fundo, texto, bordas) mudam com o tema; as de
/// destaque são as mesmas no claro e no escuro.
abstract final class AppColors {
  /// Tema em uso. Quem muda é o AppTheme.
  static bool dark = false;

  static Color get cream =>
      dark ? const Color(0xFF1B1A20) : const Color(0xFFFAF3E3);
  static Color get softCream =>
      dark ? const Color(0xFF27252E) : const Color(0xFFFFFBF4);
  static Color get sand =>
      dark ? const Color(0xFF403D49) : const Color(0xFFE6D7BC);
  static Color get ink =>
      dark ? const Color(0xFFF1ECE2) : const Color(0xFF31313D);
  static Color get muted =>
      dark ? const Color(0xFFA9A3B0) : const Color(0xFF77727C);

  /// Fundo de campos de texto.
  static Color get field =>
      dark ? const Color(0xFF312F39) : const Color(0xC7FFFFFF);

  /// Itens desligados.
  static Color get disabled =>
      dark ? const Color(0xFF211F26) : const Color(0xFFE9E5DF);
  static Color get disabledBorder =>
      dark ? const Color(0xFF35323C) : const Color(0xFFD6D1C9);

  /// Fundo escuro nos dois temas, para texto branco por cima.
  static const slate = Color(0xFF31313D);
  static const slateRaised = Color(0xFF4A4957);
  static Color get inkSurface => dark ? slateRaised : slate;

  static const orange = Color(0xFFFA7B32);
  static const yellow = Color(0xFFFDB34B);
  static Color get purple =>
      dark ? const Color(0xFFA684C4) : const Color(0xFF8A67A6);
  static const green = Color(0xFF68AD86);

  // Cards da tela inicial: uma cor por app, na mesma família terrosa.
  static const blue = Color(0xFF4A78B0);
  static const violet = Color(0xFF8A67A6);
  static const coral = Color(0xFFD0574F);
  static const teal = Color(0xFF2F8C88);
  static const pink = Color(0xFFC4628A);
  static const ochre = Color(0xFFB9822B);
  static const olive = Color(0xFF75893F);
  static const indigo = Color(0xFF5A63A6);
  static const terracotta = Color(0xFF9C5F44);
  static const moss = Color(0xFF3E6B50);
}

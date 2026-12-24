import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Formatos de um trecho, combináveis.
abstract final class TextFormat {
  static const bold = 1;
  static const italic = 2;
  static const underline = 4;
  static const strike = 8;

  /// Valem para a linha inteira.
  static const heading1 = 16;
  static const heading2 = 32;
  static const headings = heading1 | heading2;

  static TextStyle apply(TextStyle base, int bits) => base.copyWith(
    fontWeight: bits & (bold | headings) != 0 ? FontWeight.w700 : null,
    fontStyle: bits & italic != 0 ? FontStyle.italic : null,
    fontSize: bits & heading1 != 0
        ? (base.fontSize ?? 16) * 1.5
        : bits & heading2 != 0
        ? (base.fontSize ?? 16) * 1.25
        : null,
    decoration: TextDecoration.combine([
      if (bits & underline != 0) TextDecoration.underline,
      if (bits & strike != 0) TextDecoration.lineThrough,
    ]),
  );
}

/// Trecho com o mesmo formato.
class StyleRun {
  const StyleRun(this.start, this.end, this.bits);

  final int start;
  final int end;
  final int bits;

  Map<String, dynamic> toJson() => {'s': start, 'e': end, 'b': bits};

  static List<StyleRun> listFrom(Object? value) => [
    for (final run in value as List<dynamic>? ?? const [])
      if (run is Map)
        StyleRun(
          (run['s'] as num).toInt(),
          (run['e'] as num).toInt(),
          (run['b'] as num).toInt(),
        ),
  ];

  static TextSpan span(String text, List<StyleRun> runs, TextStyle base) {
    final children = <TextSpan>[];
    var at = 0;
    for (final run in runs) {
      final start = run.start.clamp(at, text.length);
      final end = run.end.clamp(start, text.length);
      if (start > at) children.add(TextSpan(text: text.substring(at, start)));
      if (end > start) {
        children.add(
          TextSpan(
            text: text.substring(start, end),
            style: TextFormat.apply(base, run.bits),
          ),
        );
      }
      at = end;
    }
    if (at < text.length) children.add(TextSpan(text: text.substring(at)));
    return TextSpan(style: base, children: children);
  }
}

/// Campo de texto com formatação. O formato acompanha o texto conforme ele é
/// digitado, apagado ou colado.
class RichTextController extends TextEditingController {
  RichTextController({super.text, List<StyleRun> runs = const []}) {
    _bits = List.filled(text.length, 0, growable: true);
    for (final run in runs) {
      final end = math.min(run.end, text.length);
      for (var i = run.start; i < end; i++) {
        _bits[i] = run.bits;
      }
    }
  }

  /// Troca tudo sem tirar o cursor do lugar (outra pessoa editou a nota).
  void load(String next, List<StyleRun> runs) {
    final at = selection;
    int clamp(int offset) => math.min(offset, next.length);
    value = TextEditingValue(
      text: next,
      selection: at.isValid
          ? TextSelection(
              baseOffset: clamp(at.baseOffset),
              extentOffset: clamp(at.extentOffset),
            )
          : at,
    );
    _bits.fillRange(0, _bits.length, 0);
    for (final run in runs) {
      _bits.fillRange(clamp(run.start), clamp(run.end), run.bits);
    }
    notifyListeners();
  }

  late List<int> _bits;

  /// Formato escolhido sem nada selecionado: vale para o que for digitado.
  int? _typing;

  @override
  set value(TextEditingValue next) {
    if (next.text != text) {
      _follow(text, next.text);
      _typing = null;
    } else if (next.selection != selection) {
      _typing = null;
    }
    super.value = next;
  }

  void _follow(String before, String after) {
    final shortest = math.min(before.length, after.length);
    var head = 0;
    while (head < shortest && before[head] == after[head]) {
      head++;
    }
    var tail = 0;
    while (tail < shortest - head &&
        before[before.length - 1 - tail] == after[after.length - 1 - tail]) {
      tail++;
    }
    final int inherited;
    if (_typing != null) {
      inherited = _typing!;
    } else if (head > 0 && before[head - 1] != '\n') {
      inherited = _bits[head - 1];
    } else {
      // Começo de linha: segue o que já havia nela.
      inherited = head < before.length && before[head] != '\n'
          ? _bits[head]
          : 0;
    }
    _bits.replaceRange(
      head,
      before.length - tail,
      List.filled(after.length - head - tail, inherited),
    );
    _alignHeadings(after);
  }

  /// Título é da linha inteira: vale o do primeiro caractere dela.
  void _alignHeadings(String text) {
    var heading = 0;
    for (var i = 0; i < text.length; i++) {
      if (i == 0 || text[i - 1] == '\n') {
        heading = text[i] == '\n' ? 0 : _bits[i] & TextFormat.headings;
      }
      _bits[i] = (_bits[i] & ~TextFormat.headings) | heading;
    }
  }

  /// Formato na seleção (o que vale para todos os caracteres) ou no cursor.
  int get current {
    final at = selection;
    if (!at.isValid) return _typing ?? 0;
    if (at.isCollapsed) {
      if (_typing != null) return _typing!;
      final start = at.start;
      if (start > 0 && text[start - 1] != '\n') return _bits[start - 1];
      return start < text.length && text[start] != '\n' ? _bits[start] : 0;
    }
    return _bits.sublist(at.start, at.end).reduce((a, b) => a & b);
  }

  void toggle(int bit) {
    final at = selection;
    if (!at.isValid) return;
    final on = current & bit == 0;
    int change(int bits) {
      if (bit & TextFormat.headings != 0) bits &= ~TextFormat.headings;
      return on ? bits | bit : bits & ~bit;
    }

    if (bit & TextFormat.headings != 0) {
      final start = at.start == 0
          ? 0
          : text.lastIndexOf('\n', at.start - 1) + 1;
      final next = text.indexOf('\n', at.end);
      final end = next < 0 ? text.length : next;
      if (start == end) _typing = change(current);
      for (var i = start; i < end; i++) {
        _bits[i] = change(_bits[i]);
      }
      _alignHeadings(text);
    } else if (at.isCollapsed) {
      _typing = change(current);
    } else {
      for (var i = at.start; i < at.end; i++) {
        _bits[i] = change(_bits[i]);
      }
    }
    notifyListeners();
  }

  void clearFormat() {
    final at = selection;
    final all = !at.isValid || at.isCollapsed;
    for (var i = all ? 0 : at.start; i < (all ? text.length : at.end); i++) {
      _bits[i] = 0;
    }
    _alignHeadings(text);
    _typing = null;
    notifyListeners();
  }

  List<StyleRun> get runs {
    final runs = <StyleRun>[];
    for (var start = 0; start < _bits.length;) {
      var end = start + 1;
      while (end < _bits.length && _bits[end] == _bits[start]) {
        end++;
      }
      if (_bits[start] != 0) runs.add(StyleRun(start, end, _bits[start]));
      start = end;
    }
    return runs;
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) => StyleRun.span(text, runs, style ?? const TextStyle());
}

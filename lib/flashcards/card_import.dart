/// Lê cartas coladas ou de um CSV: uma por linha, com frente e verso separados
/// por tabulação, ponto e vírgula, vírgula, " - " ou ":".
List<({String front, String back})> parseCards(String input) {
  final text = input.replaceFirst('\uFEFF', '').replaceAll('\r\n', '\n');
  final lines = text.split('\n').where((line) => line.trim().isNotEmpty);
  if (lines.isEmpty) return const [];

  // O separador é o que aparece em mais linhas; no empate, o mais específico.
  var best = '';
  var bestCount = 0;
  for (final separator in const ['\t', ';', ' - ', ' – ', ' = ', ',', ':']) {
    final count = lines.where((line) => line.contains(separator)).length;
    if (count > bestCount) {
      best = separator;
      bestCount = count;
    }
  }
  if (bestCount == 0) return const [];

  final cards = <({String front, String back})>[];
  for (final row in _rows(text, best)) {
    if (row.length < 2) continue;
    final front = row.first.trim();
    // Só a primeira divisão conta: o verso pode ter o separador no meio. Com
    // ";" e tabulação, as colunas a mais (ex.: etiquetas) são ignoradas.
    final back = (best == '\t' || best == ';')
        ? row[1].trim()
        : row.skip(1).join(best).trim();
    if (front.isEmpty || back.isEmpty) continue;
    cards.add((front: front, back: back));
  }
  if (cards.isNotEmpty) {
    final head = '${cards.first.front}|${cards.first.back}'.toLowerCase();
    if (const {
      'frente|verso',
      'front|back',
      'pergunta|resposta',
      'question|answer',
    }.contains(head)) {
      cards.removeAt(0);
    }
  }
  return cards;
}

/// Linhas e colunas, respeitando campos entre aspas ("a ""b"" c").
List<List<String>> _rows(String text, String separator) {
  final rows = <List<String>>[];
  var row = <String>[];
  var field = StringBuffer();
  var quoted = false;
  void endField() {
    row.add(field.toString());
    field = StringBuffer();
  }

  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (quoted) {
      if (char != '"') {
        field.write(char);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        field.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (char == '"' &&
        field.toString().trim().isEmpty &&
        _closes(text, i, separator)) {
      field.clear();
      quoted = true;
    } else if (char == '\n') {
      endField();
      rows.add(row);
      row = <String>[];
    } else if (text.startsWith(separator, i)) {
      endField();
      i += separator.length - 1;
    } else {
      field.write(char);
    }
  }
  endField();
  rows.add(row);
  return rows;
}

/// A aspa em [start] abre um campo de CSV (e não é só uma aspa do texto)?
bool _closes(String text, int start, String separator) {
  for (var i = start + 1; i < text.length; i++) {
    if (text[i] != '"') continue;
    if (i + 1 < text.length && text[i + 1] == '"') {
      i++;
      continue;
    }
    final rest = text.substring(i + 1);
    return rest.isEmpty || rest.startsWith('\n') || rest.startsWith(separator);
  }
  return false;
}

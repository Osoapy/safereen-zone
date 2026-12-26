/// Repetição espaçada baseada no SM-2 (SuperMemo 2, Piotr Woźniak, 1987) —
/// o mesmo algoritmo que serve de base para o Anki.
///
/// Cada carta guarda:
///  - `ease` (facilidade, começa em 2,5, mínimo 1,3): quanto o intervalo
///    cresce a cada acerto;
///  - `interval`: dias até a próxima revisão;
///  - `reps`: acertos seguidos;
///  - `due`: dia em que a carta volta.
///
/// Depois de responder:
///  - Errou → `reps` zera, `ease` cai 0,2 e a carta volta ainda na mesma
///    sessão (até acertar) e de novo amanhã.
///  - Acertou → você diz se foi Difícil, Bom ou Fácil:
///      * 1º acerto: Difícil/Bom = 1 dia, Fácil = 4 dias;
///      * 2º acerto: Difícil = 4, Bom = 6, Fácil = 8 dias;
///      * depois: intervalo anterior × ease (× 0,8 se Difícil, × 1,3 se Fácil).
///    Difícil também tira 0,15 da ease e Fácil soma 0,15 (ajustes do Anki
///    sobre o SM-2). Assim cartas fáceis se espaçam cada vez mais rápido e as
///    difíceis voltam com mais frequência.
library;

enum Grade { again, hard, good, easy }

extension GradeLabel on Grade {
  String get label => switch (this) {
    Grade.again => 'Errei',
    Grade.hard => 'Difícil',
    Grade.good => 'Bom',
    Grade.easy => 'Fácil',
  };
}

class CardSchedule {
  const CardSchedule({
    this.ease = defaultEase,
    this.interval = 0,
    this.reps = 0,
    this.lapses = 0,
    this.due,
  });

  static const defaultEase = 2.5;
  static const minEase = 1.3;

  final double ease;
  final int interval;
  final int reps;
  final int lapses;

  /// Dia (meia-noite local) em que a carta volta. null = carta nova.
  final DateTime? due;

  bool get isNew => due == null;

  bool isDue(DateTime today) => due != null && !due!.isAfter(dayOnly(today));

  /// Próximo estado depois de responder com [grade] no dia [today].
  CardSchedule review(Grade grade, DateTime today) {
    final day = dayOnly(today);
    if (grade == Grade.again) {
      return CardSchedule(
        ease: _clampEase(ease - .2),
        interval: 1,
        reps: 0,
        lapses: lapses + 1,
        due: _addDays(day, 1),
      );
    }
    final newEase = _clampEase(switch (grade) {
      Grade.hard => ease - .15,
      Grade.easy => ease + .15,
      _ => ease,
    });
    final int days;
    if (reps == 0) {
      days = grade == Grade.easy ? 4 : 1;
    } else if (reps == 1) {
      days = switch (grade) {
        Grade.hard => 4,
        Grade.good => 6,
        _ => 8,
      };
    } else {
      final factor = switch (grade) {
        Grade.hard => .8,
        Grade.easy => 1.3,
        _ => 1.0,
      };
      days = (interval * newEase * factor).round().clamp(interval + 1, 36500);
    }
    return CardSchedule(
      ease: newEase,
      interval: days,
      reps: reps + 1,
      lapses: lapses,
      due: _addDays(day, days),
    );
  }

  /// Quantos dias cada botão daria, para mostrar no botão ("Bom · 6 d").
  int previewDays(Grade grade, DateTime today) {
    final next = review(grade, today);
    return next.due!.difference(dayOnly(today)).inDays;
  }

  static double _clampEase(double value) => value < minEase ? minEase : value;
}

DateTime dayOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

DateTime _addDays(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day + days);

// ---------- Conferência da resposta digitada ----------

const _accents = {
  'á': 'a',
  'à': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'í': 'i',
  'ì': 'i',
  'î': 'i',
  'ï': 'i',
  'ó': 'o',
  'ò': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ú': 'u',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ç': 'c',
  'ñ': 'n',
};

/// A resposta é código Morse (só pontos e traços)?
bool isMorse(String answer) =>
    RegExp(r'^[\s.·•\-−–—_]+$').hasMatch(answer) &&
    RegExp(r'[.·•\-−–—_]').hasMatch(answer);

String normalizeAnswer(String value) {
  var text = value.toLowerCase().trim();
  if (isMorse(text)) {
    return text
        .replaceAll(RegExp(r'[·•]'), '.')
        .replaceAll(RegExp(r'[−–—_]'), '-')
        .replaceAll(RegExp(r'\s'), '');
  }
  text = text.split('').map((c) => _accents[c] ?? c).join();
  // Apóstrofo some sem virar espaço: N'Djamena = ndjamena.
  text = text.replaceAll(RegExp("['’]"), '');
  text = text.replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');
  return text.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Confere a resposta. O verso pode ter alternativas separadas por "|".
bool answerMatches(String typed, String back) {
  final guess = normalizeAnswer(typed);
  if (guess.isEmpty) return false;
  return back
      .split('|')
      .map(normalizeAnswer)
      .where((option) => option.isNotEmpty)
      .contains(guess);
}

/// Mostra Morse com símbolos legíveis (· e −).
String prettyAnswer(String back) => back
    .split('|')
    .map((part) => part.trim())
    .map(
      (part) => isMorse(part)
          ? part.replaceAll('.', '·').replaceAll('-', '−').split('').join(' ')
          : part,
    )
    .join('  ou  ');

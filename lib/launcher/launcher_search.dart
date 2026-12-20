import 'launcher_bridge.dart';
import 'launcher_config.dart';

const _accents = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', //
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', //
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', //
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', //
  'ç': 'c', 'ñ': 'n',
};

/// Minúsculas e sem acentos.
String foldText(String value) =>
    value.toLowerCase().split('').map((c) => _accents[c] ?? c).join();

/// Letra da barra A–Z ("#" para números e símbolos).
String sectionLetter(String label) {
  final folded = foldText(label.trim());
  if (folded.isEmpty) return '#';
  final first = folded[0];
  return RegExp('[a-z]').hasMatch(first) ? first.toUpperCase() : '#';
}

const alphabet = [
  '#', 'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', //
  'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z',
];

/// Apps visíveis na gaveta, já com o nome personalizado, na ordem escolhida.
List<AppEntry> visibleApps(List<AppEntry> apps, LauncherConfig config) {
  final hidden = config.hidden.toSet();
  final list = [
    for (final app in apps)
      if (!hidden.contains(app.key)) app,
  ];
  sortApps(list, config);
  return list;
}

void sortApps(List<AppEntry> list, LauncherConfig config) {
  int byName(AppEntry a, AppEntry b) {
    final la = foldText(config.labelFor(a.key, a.label));
    final lb = foldText(config.labelFor(b.key, b.label));
    // "#" (números/símbolos) primeiro, depois A–Z.
    final sa = sectionLetter(la) == '#' ? 0 : 1;
    final sb = sectionLetter(lb) == '#' ? 0 : 1;
    return sa != sb ? sa - sb : la.compareTo(lb);
  }

  if (config.drawerSort == 'usage') {
    list.sort((a, b) {
      final diff = (config.usage[b.key] ?? 0) - (config.usage[a.key] ?? 0);
      return diff != 0 ? diff : byName(a, b);
    });
  } else {
    list.sort(byName);
  }
}

/// Índice do primeiro app de cada letra (lista em ordem A–Z).
Map<String, int> letterIndex(List<AppEntry> apps, LauncherConfig config) {
  final result = <String, int>{};
  for (var i = 0; i < apps.length; i++) {
    final letter = sectionLetter(config.labelFor(apps[i].key, apps[i].label));
    result.putIfAbsent(letter, () => i);
  }
  return result;
}

/// Pontuação da busca: começa com > começa uma palavra > iniciais > contém.
/// 0 = não combina.
int searchScore(String label, String query) {
  final text = foldText(label);
  final q = foldText(query.trim());
  if (q.isEmpty) return 1;
  if (text.startsWith(q)) return 400 - text.length.clamp(0, 99);
  final words = text.split(RegExp(r'[\s\-_.:]+')).where((w) => w.isNotEmpty);
  if (words.any((w) => w.startsWith(q))) return 300 - text.length.clamp(0, 99);
  // Iniciais: "yt" acha "YouTube" (maiúsculas) e "gm" acha "Google Maps".
  final capitals = label
      .split('')
      .where((c) => c != c.toLowerCase() && c == c.toUpperCase())
      .join()
      .toLowerCase();
  final initials = words.map((w) => w[0]).join();
  if (q.length >= 2 && (initials.startsWith(q) || capitals.startsWith(q))) {
    return 200;
  }
  if (text.contains(q)) return 100 - text.length.clamp(0, 99);
  return 0;
}

/// Resultado da busca, do mais parecido ao menos.
List<AppEntry> searchApps(
  List<AppEntry> apps,
  LauncherConfig config,
  String query,
) {
  final hidden = config.hidden.toSet();
  final scored = <(AppEntry, int)>[];
  for (final app in apps) {
    if (hidden.contains(app.key) && !config.hiddenInSearch) continue;
    final score = searchScore(config.labelFor(app.key, app.label), query);
    if (score > 0) {
      scored.add((
        app,
        score * 1000 + (config.usage[app.key] ?? 0).clamp(0, 999),
      ));
    }
  }
  scored.sort((a, b) => b.$2.compareTo(a.$2));
  return [for (final item in scored) item.$1];
}

/// Mais usados (para a linha do topo da gaveta).
List<AppEntry> frequentApps(
  List<AppEntry> apps,
  LauncherConfig config, {
  int count = 5,
}) {
  final hidden = config.hidden.toSet();
  final used = [
    for (final app in apps)
      if (!hidden.contains(app.key) && (config.usage[app.key] ?? 0) > 0) app,
  ]..sort((a, b) => (config.usage[b.key] ?? 0) - (config.usage[a.key] ?? 0));
  return used.take(count).toList();
}

const _weekdays = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];
const _weekdaysLong = [
  'segunda-feira',
  'terça-feira',
  'quarta-feira',
  'quinta-feira',
  'sexta-feira',
  'sábado',
  'domingo',
];
const _months = [
  'jan', 'fev', 'mar', 'abr', 'mai', 'jun', //
  'jul', 'ago', 'set', 'out', 'nov', 'dez',
];
const _monthsLong = [
  'janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', //
  'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro',
];

/// Data da tela inicial no formato escolhido.
String formatLauncherDate(DateTime date, String format) {
  final weekday = _weekdays[date.weekday - 1];
  final weekdayLong = _weekdaysLong[date.weekday - 1];
  final month = _months[date.month - 1];
  final monthLong = _monthsLong[date.month - 1];
  return switch (format) {
    'long' => '$weekdayLong, ${date.day} de $monthLong',
    'weekday' => weekdayLong,
    'dayMonth' => '${date.day} de $monthLong',
    'dayMonthShort' => '${date.day} $month',
    _ => '$weekday, ${date.day} $month',
  };
}

/// "07:05" (24 h) ou "7:05" (12 h, sem AM/PM no relógio grande).
String formatClock(DateTime time, {required bool h24, bool seconds = false}) {
  final hour = h24 ? time.hour : (time.hour % 12 == 0 ? 12 : time.hour % 12);
  final hh = h24 ? hour.toString().padLeft(2, '0') : '$hour';
  final mm = time.minute.toString().padLeft(2, '0');
  final ss = time.second.toString().padLeft(2, '0');
  return seconds ? '$hh:$mm:$ss' : '$hh:$mm';
}

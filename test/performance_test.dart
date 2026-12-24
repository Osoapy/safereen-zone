import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:safereen_zone/flashcards/flashcard_repository.dart';
import 'package:safereen_zone/flashcards/srs.dart';
import 'package:safereen_zone/screens/tasks_page.dart';
import 'package:safereen_zone/services/media_codec.dart';

void main() {
  test('posição entre tarefas vizinhas', () {
    expect(positionBetween(null, null), 0);
    expect(positionBetween(4, null), 5);
    expect(positionBetween(null, 0), -1);
    expect(positionBetween(1, 2), 1.5);
    // Sem espaço ou repetidas: pede para renumerar.
    expect(positionBetween(1, 1), isNull);
    expect(positionBetween(1, 1 + 1e-7), isNull);
  });

  test('mover sempre para o mesmo lugar mantém a ordem até renumerar', () {
    var after = 2.0;
    var moves = 0;
    while (true) {
      final next = positionBetween(1, after);
      if (next == null) break;
      expect(next, inExclusiveRange(1, after));
      after = next;
      moves++;
    }
    expect(moves, greaterThan(15));
  });

  group('resumo dos flashcards', () {
    final day = DateTime(2026, 12, 24);
    CardSchedule due(int d) =>
        CardSchedule(reps: 1, interval: 1, due: DateTime(2026, 12, d));

    test('separa vencidas, novas e futuras', () {
      final counts = DeckCounts.fromSchedules([
        due(20),
        due(24),
        due(30),
        due(27),
        const CardSchedule(),
      ], day);
      expect((counts.due, counts.fresh), (2, 1));
      expect(counts.nextDue, DateTime(2026, 12, 27));
      final plan = counts.plan(day, left: 20);
      expect(plan.pending, 3);
      expect(plan.nextDue, DateTime(2026, 12, 27));
    });

    test('no máximo 20 por dia, contando revisões e novas', () {
      const counts = DeckCounts(due: 15, fresh: 15);
      final plan = counts.plan(day, left: 20);
      expect(plan.pending, 20);
      expect(plan.nextDue, DateTime(2026, 12, 25));
    });

    test('novas além do limite do dia voltam amanhã', () {
      const counts = DeckCounts(due: 0, fresh: 50);
      expect(counts.plan(day, left: 20).pending, 20);
      final done = counts.plan(day, left: 0);
      expect(done.pending, 0);
      expect(done.nextDue, DateTime(2026, 12, 25));
    });
  });

  test('miniatura reduz mantendo a proporção', () async {
    final photo = img.Image(width: 800, height: 600);
    for (final pixel in photo) {
      pixel.setRgb(pixel.x % 256, pixel.y % 256, (pixel.x * pixel.y) % 256);
    }
    final bytes = img.encodeJpg(photo, quality: 60);
    final thumb = await MediaCodec.thumbnail(bytes);
    final decoded = img.decodeJpg(thumb)!;
    expect((decoded.width, decoded.height), (320, 240));
    expect(thumb.length, lessThan(bytes.length ~/ 3));
  });

  test('imagem ilegível não derruba a miniatura', () async {
    final junk = Uint8List.fromList([1, 2, 3]);
    expect(await MediaCodec.thumbnail(junk), junk);
  });
}

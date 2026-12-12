import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/flashcards/flashcard_repository.dart';
import 'package:safereen_zone/widgets/emoji_picker.dart';

void main() {
  testWidgets('emoji picker returns the tapped emoji', (tester) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await showEmojiPicker(context),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('😀'));
    await tester.pumpAndSettle();
    expect(picked, '😀');
  });

  test('reminders escalate within the day and between levels', () {
    for (final level in ReminderIntensity.values) {
      final slots = reminderSlots(level);
      for (var i = 1; i < slots.length; i++) {
        final prev = slots[i - 1];
        final cur = slots[i];
        expect(cur.stage, greaterThanOrEqualTo(prev.stage));
        expect(
          cur.hour * 60 + cur.minute,
          greaterThan(prev.hour * 60 + prev.minute),
        );
      }
    }
    expect(reminderSlots(ReminderIntensity.off), isEmpty);
    expect(
      reminderSlots(ReminderIntensity.intense).length,
      greaterThan(reminderSlots(ReminderIntensity.normal).length),
    );
    expect(ReminderIntensity.light.stepUp, ReminderIntensity.normal);
    expect(ReminderIntensity.intense.stepUp, ReminderIntensity.intense);
  });
}

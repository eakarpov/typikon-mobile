import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:typikon/domain/psalter_period.dart';
import 'package:typikon/store/psalter_period.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('40 дней включительно, смещённая кафизма, два полных круга', () {
    final p = PsalterPeriod(
      start: DateTime(2026, 11, 28),
      end: DateTime(2027, 1, 6),
      firstKathisma: 13,
    );
    expect(p.days, 40);
    expect(p.kathismaOn(DateTime(2026, 11, 28)), 13);
    expect(p.kathismaOn(DateTime(2026, 12, 5)), 20);
    expect(p.kathismaOn(DateTime(2026, 12, 6)), 1);
    expect(p.kathismaOn(DateTime(2026, 12, 17)), 12);
    expect(p.kathismaOn(DateTime(2026, 12, 18)), 13);
    expect(p.kathismaOn(DateTime(2027, 1, 6)), 12);
    expect(p.kathismaOn(DateTime(2027, 1, 7)), isNull);
    expect(p.kathismaOn(DateTime(2026, 11, 27)), isNull);
    expect(
      [
        for (var i = 0; i < 40; i++)
          if (p.opensCycle(p.start.add(Duration(days: i)))) i,
      ],
      [0, 20],
    );
    expect(
      [
        for (var i = 0; i < 40; i++)
          if (p.closesCycle(p.start.add(Duration(days: i)))) i,
      ],
      [19, 39],
    );
  });
  test('отвергает неполный круг, неверный номер и время', () {
    for (final end in [DateTime(2026, 1, 19), DateTime(2025, 12, 31)]) {
      expect(
        () => PsalterPeriod(start: DateTime(2026), end: end),
        throwsFormatException,
      );
    }
    expect(
      () => PsalterPeriod(
        start: DateTime(2026),
        end: DateTime(2026, 1, 20),
        firstKathisma: 21,
      ),
      throwsFormatException,
    );
    expect(
      () => PsalterPeriod(
        start: DateTime(2026),
        end: DateTime(2026, 1, 20),
        reminderMinutes: 1440,
      ),
      throwsFormatException,
    );
  });
  test(
    'календарные дни устойчивы к времени суток и переходу часового пояса',
    () {
      final p = PsalterPeriod(
        start: DateTime(2026, 3, 20, 23),
        end: DateTime(2026, 4, 8, 1),
      );
      expect(p.days, 20);
      expect(p.indexOn(DateTime(2026, 3, 29, 23, 59)), 9);
    },
  );
  test(
    'период, время и отметки сохраняются; отметка не меняет оригинал',
    () async {
      final p = PsalterPeriod(
        start: DateTime(2026),
        end: DateTime(2026, 1, 20),
        reminderMinutes: 1215,
      );
      final marked = p.mark(DateTime(2026), true);
      expect(p.completed, isEmpty);
      expect(marked.isComplete(DateTime(2026)), isTrue);
      await savePsalterPeriod(marked);
      final restored = (await loadPsalterPeriod())!;
      expect(restored.reminderMinutes, 1215);
      expect(restored.isComplete(DateTime(2026)), isTrue);
      expect(restored.mark(DateTime(2026), false).completed, isEmpty);
      await savePsalterPeriod(null);
      expect(await loadPsalterPeriod(), isNull);
    },
  );
}

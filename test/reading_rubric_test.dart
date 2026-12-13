import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redux/redux.dart';
import 'package:typikon/dto/posledovanie.dart';
import 'package:typikon/pages/posledovanie_page.dart';
import 'package:typikon/store/models/models.dart';
import 'package:typikon/store/rootReducer.dart';
import 'package:typikon/utils/service_night_palette.dart';

void main() {
  final light = ThemeData(
    colorScheme: const ColorScheme.light(primary: Colors.green),
  );
  final dark = ThemeData(
    colorScheme: const ColorScheme.dark(primary: Colors.green),
  );
  final cases = [
    ('light', light, Colors.white),
    ('dark', dark, Colors.black),
    ('custom dark background in light theme', light, Colors.black),
    ('custom light background in dark theme', dark, Colors.white),
    ('night service palette', serviceNightTheme(dark), Colors.black),
  ];
  for (final (name, theme, background) in cases) {
    for (final readingNotes in [false, true]) {
      testWidgets(
        'prayer rubrics are red and readable: $name, book notes $readingNotes',
        (tester) async {
          final store = Store<AppState>(
            appReducer,
            initialState: AppState(
              common: AppState.init().common,
              settings: Settings(
                backgroundColor: background,
                fontColor: Colors.purple,
              ),
            ),
          );
          await tester.pumpWidget(
            StoreProvider<AppState>(
              store: store,
              child: MaterialApp(
                theme: theme,
                home: Scaffold(
                  body: PosledovanieRowView(
                    readingNotes: readingNotes,
                    row: const PosledovanieRow(
                      label: 'Молитва',
                      lead: 'Чтец',
                      text: 'Текст молитвы',
                      repeatCount: 3,
                      poklon: true,
                      note: 'Указание',
                    ),
                  ),
                ),
              ),
            ),
          );
          final night = name == 'night service palette';
          final expected = night
              ? ServiceNightPalette.accent
              : background == Colors.white
              ? const Color(0xFFB71C1C)
              : const Color(0xFFFF8A80);
          for (final text in [
            'Молитва',
            'Чтец:',
            'по 3',
            '(поклон)',
            'Указание',
          ]) {
            final color = tester.widget<Text>(find.text(text)).style!.color!;
            expect(color, expected, reason: text);
            expect(color.r, greaterThan(color.g));
            final ink = color.computeLuminance();
            final paper = background.computeLuminance();
            final contrast = ink > paper
                ? (ink + 0.05) / (paper + 0.05)
                : (paper + 0.05) / (ink + 0.05);
            expect(contrast, greaterThanOrEqualTo(4.5), reason: text);
          }
          expect(
            tester.widget<Text>(find.text('Текст молитвы')).style!.color,
            night ? ServiceNightPalette.foreground : Colors.purple,
          );
        },
      );
    }
  }
}

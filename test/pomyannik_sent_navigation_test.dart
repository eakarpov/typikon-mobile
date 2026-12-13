import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typikon/dto/pomyannik.dart';
import 'package:typikon/pages/menu_entries.dart';
import 'package:typikon/pages/pomyannik_page.dart';

void main() {
  testWidgets(
    'sent notes open from book overflow and stay out of the main menu',
    (t) async {
      expect(
        allMenuEntries.where((e) => e.route == '/pomyannik/sent'),
        isEmpty,
      );
      await t.pumpWidget(
        MaterialApp(
          home: PomyannikPage(
            null,
            bookLoader: (_) async => {
              'items': <Map<String, dynamic>>[],
              'settings': <String, dynamic>{},
            },
            vocabularyLoader: () async => const Vocabulary(),
          ),
          routes: {
            '/pomyannik/sent': (_) =>
                const Scaffold(body: Text('История поданных записок')),
          },
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byType(PopupMenuButton<String>));
      await t.pumpAndSettle();
      await t.tap(find.text('Мои поданные записки'));
      await t.pumpAndSettle();
      expect(find.text('История поданных записок'), findsOneWidget);
    },
  );
}

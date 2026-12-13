import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:typikon/domain/psalter_period.dart';
import 'package:typikon/store/psalter_period.dart';
import 'package:typikon/pages/psalter_period_page.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dexterous.com/flutter/local_notifications'),
          (_) async => null,
        );
  });
  testWidgets(
    'на узком экране показывает кафизму дня, границы двух кругов и сохраняет настройки',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final today = psalterDate(DateTime.now());
      await savePsalterPeriod(
        PsalterPeriod(
          start: today,
          end: today.add(const Duration(days: 39)),
          firstKathisma: 13,
        ),
      );
      await t.pumpWidget(const MaterialApp(home: PsalterPeriodPage()));
      await t.pumpAndSettle();
      expect(find.text('Сегодня · 13-я кафизма'), findsOneWidget);
      expect(find.text('40 дней · 2 круг(а)'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.text('Сохранить период'));
      await t.pumpAndSettle();
      await t.tap(find.text('Сохранить период'));
      for (
        var i = 0;
        i < 100 && find.text('Период чтения сохранён').evaluate().isEmpty;
        i++
      ) {
        await t.pump(const Duration(milliseconds: 10));
      }
      await t.pumpAndSettle();
      expect((await loadPsalterPeriod())!.firstKathisma, 13);
      expect(find.text('Период чтения сохранён'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}

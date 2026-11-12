import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:typikon/store/store.dart';
import 'package:typikon/store/actions/actions.dart';
import 'package:typikon/store/psalter_prayers.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final store = await createReduxStore();
    store.dispatch(SignInSuccessAction(userId: 'owner-a'));
  });
  test(
    'snapshot is separate for place, account and gender; none stays empty',
    () async {
      Future<Map<String, dynamic>> success(String place, String gender) async =>
          {
            'place': place,
            'prayers': place == 'psalter-3'
                ? []
                : [
                    {
                      'text': '$place $gender',
                      'for': place == 'psalter-1' ? 'living' : 'departed',
                    },
                  ],
          };
      Future<Map<String, dynamic>> offline(String p, String g) async =>
          throw Exception('offline');
      expect(
        (await loadPlacePrayers(
          'psalter-1',
          'm',
          fetch: success,
        )).living.single.text,
        'psalter-1 m',
      );
      expect(
        (await loadPlacePrayers(
          'psalter-2',
          'm',
          fetch: success,
        )).departed.single.text,
        'psalter-2 m',
      );
      expect(
        (await loadPlacePrayers('psalter-3', 'm', fetch: success)).hasPrayers,
        isFalse,
      );
      final cached = await loadPlacePrayers('psalter-1', 'm', fetch: offline);
      expect(cached.stale, isTrue);
      expect(cached.living.single.text, 'psalter-1 m');
      expect(
        (await loadPlacePrayers('psalter-3', 'm', fetch: offline)).hasPrayers,
        isFalse,
      );
      expect(
        (await loadPlacePrayers('psalter-1', 'f', fetch: offline)).unavailable,
        isTrue,
      );
      appStore!.dispatch(SignInSuccessAction(userId: 'owner-b'));
      expect(
        (await loadPlacePrayers('psalter-1', 'm', fetch: offline)).unavailable,
        isTrue,
      );
    },
  );
  test(
    'account switch while request is running discards the response',
    () async {
      final result = await loadPlacePrayers(
        'psalter-1',
        'm',
        fetch: (p, g) async {
          appStore!.dispatch(SignInSuccessAction(userId: 'owner-b'));
          return {
            'prayers': [
              {'text': 'private', 'for': 'living'},
            ],
          };
        },
      );
      expect(result.unavailable, isTrue);
      expect(result.hasPrayers, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getKeys().where((k) => k.startsWith('commemoration.v1.')),
        isEmpty,
      );
    },
  );
}

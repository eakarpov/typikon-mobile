import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redux/redux.dart';
import 'package:typikon/components/psalter_book_prayers.dart';
import 'package:typikon/dto/posledovanie.dart';
import 'package:typikon/store/models/models.dart';
import 'package:typikon/store/rootReducer.dart';
import 'package:typikon/store/actions/actions.dart';
import 'package:typikon/utils/script_convert.dart';

void main() {
  testWidgets('книжный слой и шрифт меняются вместе с выбранным письмом', (
    t,
  ) async {
    final store = Store<AppState>(appReducer, initialState: AppState.init());
    var calls = 0;
    await t.pumpWidget(
      StoreProvider<AppState>(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: PsalterBookPrayers(
              before: true,
              loader: (_) async {
                calls++;
                final civil = store.state.settings.script == scriptCivil;
                return Posledovanie(
                  lang: civil ? 'cu_gr' : 'cu',
                  rows: [
                    PosledovanieRow(
                      text: civil ? 'Го́споди, поми́луй.' : 'Гдⷭ҇и, поми́лꙋй.',
                      note: civil ? 'Молитва' : 'Мл҃тва',
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(
      t.widget<Text>(find.text('Гдⷭ҇и, поми́лꙋй.')).style!.fontFamily,
      'Monomakh',
    );
    expect(t.widget<Text>(find.text('Мл҃тва')).style!.fontFamily, 'Monomakh');
    store.dispatch(ChangeScriptAction(scriptCivil));
    await t.pumpAndSettle();
    expect(
      t.widget<Text>(find.text('Го́споди, поми́луй.')).style!.fontFamily,
      'OldStandard',
    );
    expect(find.text('Гдⷭ҇и, поми́лꙋй.'), findsNothing);
    expect(calls, 2);
  });
}

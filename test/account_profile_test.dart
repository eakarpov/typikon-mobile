import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redux/redux.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:typikon/apiMapper/personal_profile.dart';
import 'package:typikon/dto/personal_profile.dart';
import 'package:typikon/pages/account_page.dart';
import 'package:typikon/store/models/models.dart';
import 'package:typikon/store/actions/actions.dart';
import 'package:typikon/store/rootReducer.dart';
import 'package:typikon/store/auth_token.dart';

class ProfileFake extends PersonalProfileRepository {
  PersonalProfile profile = const PersonalProfile(
    userId: 'u',
    name: 'Иван',
    surname: 'Петров',
    email: 'ivan@example.com',
    phone: '',
  );
  PersonalProfile? saved;
  bool fail = false;
  @override
  Future<PersonalProfile> load(String id) async => PersonalProfile(
    userId: id,
    name: profile.name,
    surname: profile.surname,
    email: profile.email,
    phone: profile.phone,
  );
  @override
  Future<void> save(PersonalProfile p) async {
    if (fail) throw Exception('Эта почта уже указана в другой учётной записи.');
    saved = p;
    profile = p;
  }
}

String cookie(String owner) =>
    'e30.${base64Url.encode(utf8.encode(jsonEncode({'userId': owner}))).replaceAll('=', '')}.signature';
void main() {
  tearDown(resetSessionCookieSource);
  for (final priest in [false, true])
    testWidgets(
      'profile fields can be edited by ${priest ? 'priest' : 'lay reader'}',
      (t) async {
        final store = Store<AppState>(
          appReducer,
          initialState: AppState.init(),
        );
        store.dispatch(SignInSuccessAction(userId: 'u'));
        store.dispatch(CommemoratorCheckedAction(priest));
        final repository = ProfileFake();
        await t.pumpWidget(
          StoreProvider(
            store: store,
            child: MaterialApp(home: AccountPage(repository: repository)),
          ),
        );
        await t.pumpAndSettle();
        await t.enterText(find.byKey(const ValueKey('profile-name')), 'Пётр');
        await t.enterText(
          find.byKey(const ValueKey('profile-phone')),
          '+7 900 000 00 00',
        );
        await t.ensureVisible(find.text('Сохранить данные'));
        await t.tap(find.text('Сохранить данные'));
        await t.pumpAndSettle();
        expect(repository.saved?.name, 'Пётр');
        expect(repository.saved?.phone, '+7 900 000 00 00');
        expect(store.state.auth.isCommemorator, priest);
        expect(find.text('Данные сохранены'), findsOneWidget);
      },
    );
  testWidgets('invalid or conflicting email keeps unsaved input', (t) async {
    final store = Store<AppState>(appReducer, initialState: AppState.init());
    store.dispatch(SignInSuccessAction(userId: 'u'));
    final repository = ProfileFake()..fail = true;
    await t.pumpWidget(
      StoreProvider(
        store: store,
        child: MaterialApp(home: AccountPage(repository: repository)),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('profile-email')), 'wrong');
    await t.ensureVisible(find.text('Сохранить данные'));
    await t.tap(find.text('Сохранить данные'));
    await t.pumpAndSettle();
    expect(repository.saved, isNull);
    await t.enterText(
      find.byKey(const ValueKey('profile-email')),
      'other@example.com',
    );
    await t.ensureVisible(find.text('Сохранить данные'));
    await t.tap(find.text('Сохранить данные'));
    await t.pumpAndSettle();
    expect(
      find.text('Эта почта уже указана в другой учётной записи.'),
      findsOneWidget,
    );
    expect(find.text('other@example.com'), findsOneWidget);
  });
  testWidgets('switching accounts removes the previous form draft', (t) async {
    final store = Store<AppState>(appReducer, initialState: AppState.init());
    store.dispatch(SignInSuccessAction(userId: 'u'));
    final repository = ProfileFake();
    await t.pumpWidget(
      StoreProvider(
        store: store,
        child: MaterialApp(home: AccountPage(repository: repository)),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const ValueKey('profile-name')),
      'Несохранённый черновик',
    );
    store.dispatch(SignOutAction());
    store.dispatch(SignInSuccessAction(userId: 'other'));
    await t.pumpAndSettle();
    expect(find.text('Несохранённый черновик'), findsNothing);
  });
  test(
    'profile transport sends only web fields with the captured owner cookie',
    () async {
      readSessionCookie = () async => cookie('u');
      http.Request? sent;
      final repository = PersonalProfileRepository(
        client: MockClient((r) async {
          sent = r;
          return http.Response('null', 200);
        }),
      );
      await repository.save(
        const PersonalProfile(
          userId: 'u',
          name: '  Иван ',
          surname: 'Петров',
          email: '',
          phone: '',
        ),
      );
      expect(sent?.url.path, '/api/profile');
      expect(sent?.headers['cookie'], 'session=${cookie('u')}');
      expect(jsonDecode(sent!.body), {
        'data': {'name': 'Иван', 'surname': 'Петров', 'email': '', 'phone': ''},
      });
    },
  );
  test('saving under a different account never sends a request', () async {
    readSessionCookie = () async => cookie('other');
    var calls = 0;
    final repository = PersonalProfileRepository(
      client: MockClient((r) async {
        calls++;
        return http.Response('null', 200);
      }),
    );
    await expectLater(
      repository.save(const PersonalProfile(userId: 'u', name: 'Иван')),
      throwsException,
    );
    expect(calls, 0);
  });
  test(
    'session parsing discards authentication, roles and priest metadata',
    () {
      final p = PersonalProfile.fromSession({
        'isAuth': true,
        'userId': 'u',
        'user': {
          'name': 'Иван',
          'roles': ['admin'],
          'auth': {
            'google': {'userId': 'secret'},
          },
          'diocese': 'Епархия',
        },
      });
      expect(p.toInput(), {
        'name': 'Иван',
        'surname': '',
        'email': '',
        'phone': '',
      });
    },
  );
}

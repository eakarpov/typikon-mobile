import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redux/redux.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:typikon/components/quick_access_block.dart';
import 'package:typikon/components/quick_access_settings.dart';
import 'package:typikon/pages/settings_page.dart';
import 'package:typikon/pages/posledovanie_page.dart';
import 'package:typikon/routes.dart';
import 'package:typikon/store/models/models.dart';
import 'package:typikon/store/actions/actions.dart';
import 'package:typikon/store/rootReducer.dart';
import 'package:typikon/store/middleware/sharedPref.dart';
import 'package:typikon/utils/quick_access.dart';

Store<AppState> makeStore({
  List<String> ids = const [],
  List<Middleware<AppState>> middleware = const [],
}) => Store<AppState>(
  appReducer,
  initialState: AppState(
    common: AppState.init().common,
    settings: Settings(quickAccess: ids),
  ),
  middleware: middleware,
);
Widget shell(
  Store<AppState> store,
  Widget child, {
  RouteFactory? onGenerateRoute,
}) => StoreProvider<AppState>(
  store: store,
  child: MaterialApp(
    home: Scaffold(body: child),
    onGenerateRoute: onGenerateRoute,
  ),
);

Route<dynamic>? route(RouteSettings settings) =>
    generateRoute(settings, hasSkippedUpdate: false, skipUpdateWindow: (_) {});

void main() {
  test('all 20 agreed destinations resolve with valid reader arguments', () {
    expect(quickAccessEntries.length, 20);
    expect(quickAccessEntries.map((e) => e.id).toSet().length, 20);
    for (final entry in quickAccessEntries) {
      expect(
        route(RouteSettings(name: entry.route, arguments: entry.arguments)),
        isNotNull,
        reason: entry.id,
      );
      if (entry.route == '/posledovanie') {
        expect(parsePosledovanieArgument(entry.arguments as String), isNotNull);
      }
    }
  });
  test(
    'old settings default to no shortcuts and malformed saved choices are bounded',
    () {
      expect(Settings.fromJson({}).quickAccess, isEmpty);
      final restored = Settings.fromJson({
        'quickAccess': [
          'missing',
          3,
          'bible',
          'bible',
          ...quickAccessEntries.map((e) => e.id),
        ],
      });
      expect(restored.quickAccess.length, 6);
      expect(restored.quickAccess.first, 'bible');
      expect(restored.quickAccess.toSet().length, 6);
    },
  );
  test(
    'selection survives real persistence and unrelated settings changes',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = makeStore(middleware: [SharedPrefMiddleware(prefs).call]);
      await store.dispatch(ChangeQuickAccessAction(['bible', 'morning']));
      await store.dispatch(ChangeFontSizeAction(20));
      await store.dispatch(ResetReadingColorsAction());
      final saved =
          jsonDecode(prefs.getString(APP_STATE_KEY)!) as Map<String, dynamic>;
      expect(Settings.fromJson(saved['settings']).quickAccess, [
        'bible',
        'morning',
      ]);
      final fresh = makeStore(middleware: [SharedPrefMiddleware(prefs).call]);
      await fresh.dispatch(FetchItemsAction());
      expect(fresh.state.settings.quickAccess, ['bible', 'morning']);
      fresh.dispatch(ChangeQuickAccessAction([]));
      expect(fresh.state.settings.quickAccess, isEmpty);
    },
  );
  testWidgets(
    'seventh choice warns without replacing a choice; removing frees a slot',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = makeStore(
        ids: quickAccessEntries.take(6).map((e) => e.id).toList(),
      );
      await tester.pumpWidget(shell(store, const QuickAccessSettings()));
      await tester.ensureVisible(
        find.byKey(const ValueKey('quick-access-companion')),
      );
      await tester.tap(find.byKey(const ValueKey('quick-access-companion')));
      await tester.pump();
      expect(find.text(quickAccessLimitMessage), findsOneWidget);
      expect(store.state.settings.quickAccess.length, 6);
      expect(store.state.settings.quickAccess, isNot(contains('companion')));
      await tester.ensureVisible(
        find.byKey(const ValueKey('quick-access-morning')),
      );
      await tester.tap(find.byKey(const ValueKey('quick-access-morning')));
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(const ValueKey('quick-access-companion')),
      );
      await tester.tap(find.byKey(const ValueKey('quick-access-companion')));
      await tester.pump();
      expect(store.state.settings.quickAccess.length, 6);
      expect(store.state.settings.quickAccess.last, 'companion');
    },
  );
  testWidgets('changing selected order updates home and survives restart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = makeStore(
      ids: ['bible', 'morning', 'prayers'],
      middleware: [SharedPrefMiddleware(prefs).call],
    );
    await tester.pumpWidget(shell(store, const QuickAccessSettings()));
    expect(
      tester
          .widget<IconButton>(
            find.byKey(const ValueKey('quick-access-up-bible')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(
            find.byKey(const ValueKey('quick-access-down-prayers')),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const ValueKey('quick-access-down-bible')));
    await tester.pumpAndSettle();
    expect(store.state.settings.quickAccess, ['morning', 'bible', 'prayers']);
    await tester.tap(find.byKey(const ValueKey('quick-access-up-prayers')));
    await tester.pumpAndSettle();
    expect(store.state.settings.quickAccess, ['morning', 'prayers', 'bible']);
    final fresh = makeStore(middleware: [SharedPrefMiddleware(prefs).call]);
    await fresh.dispatch(FetchItemsAction());
    expect(fresh.state.settings.quickAccess, ['morning', 'prayers', 'bible']);
    await tester.pumpWidget(shell(fresh, const QuickAccessBlock()));
    final morning = tester.getTopLeft(
      find.byKey(const ValueKey('quick-access-tile-morning')),
    );
    final prayers = tester.getTopLeft(
      find.byKey(const ValueKey('quick-access-tile-prayers')),
    );
    final bible = tester.getTopLeft(
      find.byKey(const ValueKey('quick-access-tile-bible')),
    );
    expect(morning.dy, prayers.dy);
    expect(morning.dx, lessThan(prayers.dx));
    expect(bible.dy, greaterThan(morning.dy));
    expect(tester.takeException(), isNull);
  });
  testWidgets('empty block opens its own settings tab', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      shell(makeStore(), const QuickAccessBlock(), onGenerateRoute: route),
    );
    expect(find.text('Быстрый доступ'), findsOneWidget);
    expect(find.byType(InkWell).evaluate().length, greaterThan(0));
    await tester.tap(find.text('Выберите до 6 пунктов в настройках'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.byType(QuickAccessSettings), findsOneWidget);
    expect(
      find.text(
        'Выбрано 0 из 6. Можно изменить порядок выбранных плашек ниже.',
      ),
      findsOneWidget,
    );
  });
  testWidgets(
    'six tiles stay in two columns on narrow screen with large text and navigate directly',
    (tester) async {
      tester.view.physicalSize = const Size(320, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      RouteSettings? opened;
      final store = makeStore(
        ids: [
          'morning',
          'evening',
          'communion',
          'companion',
          'bible',
          'prayers',
        ],
      );
      await tester.pumpWidget(
        shell(
          store,
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
            child: const SingleChildScrollView(child: QuickAccessBlock()),
          ),
          onGenerateRoute: (settings) {
            opened = settings;
            return MaterialPageRoute(
              builder: (_) => const Scaffold(body: Text('Opened')),
            );
          },
        ),
      );
      final first = find.byKey(const ValueKey('quick-access-tile-morning'));
      final second = find.byKey(const ValueKey('quick-access-tile-evening'));
      final third = find.byKey(const ValueKey('quick-access-tile-communion'));
      expect(tester.getTopLeft(first).dy, tester.getTopLeft(second).dy);
      expect(
        tester.getTopLeft(second).dx,
        greaterThan(tester.getTopLeft(first).dx),
      );
      expect(
        tester.getTopLeft(third).dy,
        greaterThan(tester.getTopLeft(first).dy),
      );
      expect(tester.takeException(), isNull);
      await tester.tap(first);
      await tester.pumpAndSettle();
      expect(opened?.name, '/posledovanie');
      expect(
        parsePosledovanieArgument(opened!.arguments as String)?.key,
        'utrennie',
      );
    },
  );
}

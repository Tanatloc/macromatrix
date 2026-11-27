import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:macromatrix/app_version.dart';
import 'package:macromatrix/data/food_db.dart';
import 'package:macromatrix/data/user_db.dart';
import 'package:macromatrix/i18n.dart';
import 'package:macromatrix/platform/reminders.dart';
import 'package:macromatrix/state/app_state.dart';
import 'package:macromatrix/sync/account.dart';
import 'package:macromatrix/ui/screens/pro_screen.dart';
import 'package:macromatrix/ui/screens/settings_screen.dart';
import 'package:macromatrix/ui/theme.dart';
import 'package:macromatrix/ui/widgets/about_links.dart';


/// Bevindingen van de Google Play-reviewer, ronde 11 (GP-2, GP-3, GP-5, GP-7, GP-8, GP-9).

void main() {
  late FoodDb foods;
  setUpAll(() async {
    setAppLang(AppLang.en);
    await initializeDateFormatting('en');
    foods = FoodDb(sqlite3.open('assets/db/foods.db', mode: OpenMode.readOnly));
  });

  AppState newState() => AppState(foods: foods, user: UserDb(sqlite3.openInMemory()));

  Future<void> pump(WidgetTester tester, List<SingleChildWidget> providers, Widget home) async {
    tester.view.physicalSize = const Size(412, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: providers,
        child: MaterialApp(theme: buildTheme(Brightness.light), home: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('GP-2 Pro zonder winkel', () {
    testWidgets('geen actieve abonneerknop, wel meteen "Coming soon" op die plek', (tester) async {
      final s = newState();
      await pump(tester, [ChangeNotifierProvider<AppState>.value(value: s)], const ProScreen());
      expect(find.byKey(const ValueKey('pro-subscribe')), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Subscribe'), findsNothing);
      final soon = find.byKey(const ValueKey('pro-coming-soon'));
      expect(soon, findsOneWidget);
      expect(find.descendant(of: soon, matching: find.textContaining('Coming soon')), findsOneWidget);
      // Direct onder de prijzen, niet pas onderaan de pagina
      final prices = tester.getRect(find.byKey(const ValueKey('pro-prices')));
      expect(prices.contains(tester.getCenter(soon)), isTrue);
      // GP-3: geen "onbeperkt" meer, wel de echte grens
      expect(find.textContaining('Unlimited'), findsNothing);
      expect(find.textContaining('up to 50 photos a day'), findsOneWidget);
    });
  });

  group('GP-5 Over in Instellingen', () {
    testWidgets('privacybeleid, voorwaarden, account verwijderen, contact en versie', (tester) async {
      final s = newState();
      final opened = <String>[];
      final before = openAboutLink;
      openAboutLink = (t) async => opened.add(t);
      addTearDown(() => openAboutLink = before);
      await pump(tester, [
        ChangeNotifierProvider<AppState>.value(value: s),
        ChangeNotifierProvider<Account>(create: (_) => Account(s.user, onRemoteChanges: () {})),
        Provider.value(value: Reminders(s)),
      ], const SettingsScreen());
      for (final k in ['privacy', 'terms', 'delete', 'contact']) {
        await tester.ensureVisible(find.byKey(ValueKey('about-$k')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('about-$k')));
        await tester.pump();
      }
      expect(opened, ['/privacy/', '/terms/', '/delete-account/', 'mailto:support@macromatrix.eu']);
      expect(find.text('Privacy policy'), findsOneWidget);
      expect(find.text('support@macromatrix.eu'), findsOneWidget);
      expect(find.text('MacroMatrix version $appVersion'), findsOneWidget);
    });

    test('de getoonde versie is die van pubspec.yaml', () {
      final v = RegExp(r'^version:\s*([0-9.]+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
      expect(appVersion, v);
    });
  });

}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:macromatrix/data/food_db.dart';
import 'package:macromatrix/data/user_db.dart';
import 'package:macromatrix/i18n.dart';
import 'package:macromatrix/nutrition/supplement_advice.dart';
import 'package:macromatrix/nutrition/supplements.dart';
import 'package:macromatrix/state/app_state.dart';
import 'package:macromatrix/ui/screens/supplements_screen.dart';
import 'package:macromatrix/ui/theme.dart';

Supplement sup(String id) => supplementCatalog.firstWhere((s) => s.id == id);

SupplementAdvice only(List<SupplementAdvice> list, String title) => list.singleWhere((a) => a.title.startsWith(title));

void main() {
  setUpAll(() => setAppLang(AppLang.nl));

  test('alle supplementen samen boven de bovengrens', () {
    final a = supplementAdvice(supplements: [sup('vitd75'), sup('vitdk2'), sup('multi')]);
    final d = only(a, 'Vitamine D');
    expect(d.kind, AdviceKind.warning);
    expect(d.text, allOf(contains('105 µg'), contains('100 µg'), contains('Multivitamine')));
    expect(only(supplementAdvice(supplements: [sup('mg300')]), 'Magnesium').text, contains('250'));
    expect(supplementAdvice(supplements: [sup('vitd25'), sup('mg200')]), isEmpty);
  });

  testWidgets('supplementenscherm: "Veilig gebruik" openklappen', (tester) async {
    tester.view.physicalSize = const Size(340, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = AppState(
      foods: FoodDb(sqlite3.open('assets/db/foods.db', mode: OpenMode.readOnly)),
      user: UserDb(sqlite3.openInMemory()),
    );
    s.addSupplement(sup('zn25'));
    s.addSupplement(sup('multi'));
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: s,
        child: MaterialApp(theme: buildTheme(Brightness.light), home: const SupplementsScreen()),
      ),
    );
    expect(find.text('Veilig gebruik'), findsOneWidget);
    await tester.tap(find.text('Zink: te veel'));
    await tester.pump();
    expect(find.textContaining('veilige bovengrens'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3, OpenMode;
import 'package:macromatrix/data/food.dart';
import 'package:macromatrix/data/food_db.dart';
import 'package:macromatrix/data/user_db.dart';
import 'package:macromatrix/i18n.dart';
import 'package:macromatrix/nutrition/challenges.dart';
import 'package:macromatrix/state/app_state.dart';
import 'package:macromatrix/state/challenge_days.dart';
import 'package:macromatrix/ui/theme.dart';
import 'package:macromatrix/ui/widgets/challenges_view.dart';

void main() {
  setUpAll(() async {
    setAppLang(AppLang.en);
    await initializeDateFormatting(appLocale);
  });

  AppState newState() => AppState(
    foods: FoodDb(sqlite3.open('assets/db/foods.db', mode: OpenMode.readOnly)),
    user: UserDb(sqlite3.openInMemory()),
  );

  DateTime today() {
    final n = logicalNow();
    return DateTime(n.year, n.month, n.day);
  }

  DateTime daysAgo(int n) {
    final t = today();
    return DateTime(t.year, t.month, t.day - n);
  }

  // Eigen producten met precies bekende waarden per 100 g
  const fiberBar = Food(ref: 'custom:fiber', name: 'Fibre bar', source: FoodSource.custom, per100g: {'energy': 300, 'fiber': 10, 'free_sugars': 0});
  const candy = Food(ref: 'custom:candy', name: 'Candy', source: FoodSource.custom, per100g: {'energy': 400, 'sugars': 50, 'free_sugars': 50});
  const shake = Food(ref: 'custom:shake', name: 'Protein shake', source: FoodSource.custom, per100g: {'energy': 400, 'protein': 80});

  void log(AppState s, DateTime day, Food f, double grams) {
    s.setDate(day);
    s.addFood(f, meal: Meal.lunch, grams: grams, quantity: grams);
    s.goToToday();
  }

  group('dagbeoordeling per sjabloon', () {
    ChallengeTemplate builtin(String id) => builtinChallenges.firstWhere((t) => t.id == id);
    ChallengeDayStatus eval(String id, double v, {bool today = false, bool logged = true, double? goal}) => evaluateChallengeDay(
      builtin(id),
      ChallengeDayInput(logged: logged, value: v, goal: goal),
      today: today,
    );

    test('30 g vezels: minstens', () {
      expect(eval('fiber30', 30), ChallengeDayStatus.met);
      expect(eval('fiber30', 29.9), ChallengeDayStatus.missed);
      expect(eval('fiber30', 12, today: true), ChallengeDayStatus.open);
      expect(eval('fiber30', 31, today: true), ChallengeDayStatus.met);
      expect(eval('fiber30', 0, logged: false), ChallengeDayStatus.missed);
    });

    test('vrije suikers: hoogstens, en een lege dag telt niet als gehaald', () {
      expect(eval('sugar_week', 25), ChallengeDayStatus.met);
      expect(eval('sugar_week', 26), ChallengeDayStatus.missed);
      expect(eval('sugar_week', 10, today: true), ChallengeDayStatus.open);
      expect(eval('sugar_week', 40, today: true), ChallengeDayStatus.missed);
      expect(eval('sugar_week', 0, logged: false), ChallengeDayStatus.missed);
      expect(eval('sugar_week', 0, logged: false, today: true), ChallengeDayStatus.open);
    });

    test('5 porties groenten en natrium', () {
      expect(eval('veg5', 5), ChallengeDayStatus.met);
      expect(eval('veg5', 4.5), ChallengeDayStatus.missed);
      expect(eval('sodium14', 1999), ChallengeDayStatus.met);
      expect(eval('sodium14', 2400), ChallengeDayStatus.missed);
      expect(eval('water21', 2000), ChallengeDayStatus.met);
    });

    test('eiwitdoel: 95% van je eigen doel, 10 van de 14 dagen', () {
      final t = builtin('protein10of14');
      expect(t.days, 14);
      expect(t.need, 10);
      expect(eval('protein10of14', 95, goal: 100), ChallengeDayStatus.met);
      expect(eval('protein10of14', 90, goal: 100), ChallengeDayStatus.missed);
      expect(eval('protein10of14', 200), ChallengeDayStatus.missed, reason: 'zonder doel geen gehaalde dag');
    });

    test('sjablonen hebben een naam en overleven JSON', () {
      for (final t in builtinChallenges) {
        expect(t.name, isNotEmpty);
        expect(ChallengeTemplate.fromJson(t.toJson()), t);
      }
      const custom = ChallengeTemplate(id: 'custom', nutrient: 'vit_c', rule: ChallengeRule.min, amount: 90, days: 10, need: 8);
      expect(custom.name, 'At least 90 mg vitamin c, 8 of 10 days');
      expect(ChallengeTemplate.fromJson(custom.toJson()), custom);
    });

    test('een lopende uitdaging: ring, gewonnen en niet meer haalbaar', () {
      final start = daysAgo(3);
      final c = Challenge(id: 'x', template: builtin('fiber30').copyWith(), start: start);
      // Dag 0 en 2 gehaald, dag 1 niets gelogd, vandaag nog open
      final p = challengeProgress(
        c,
        today(),
        (d) => d == start || d == daysAgo(1) ? const ChallengeDayInput(logged: true, value: 31) : const ChallengeDayInput(logged: true, value: 5),
      );
      expect(p.statuses.take(4), [ChallengeDayStatus.met, ChallengeDayStatus.missed, ChallengeDayStatus.met, ChallengeDayStatus.open]);
      expect(p.met, 2);
      expect(p.missed, 1);
      expect(p.remaining, 27);
      expect(p.dayNumber(today()), 4);
      expect(p.lost, isTrue, reason: '30 van de 30 kan niet meer na een gemiste dag');
      expect(p.pushable().length, 4);
      expect(p.pushable()[dayKey(today())], isFalse);

      const short = ChallengeTemplate(id: 'custom', nutrient: 'fiber', rule: ChallengeRule.min, amount: 30, days: 3, need: 2);
      final done = challengeProgress(
        Challenge(id: 'y', template: short, start: daysAgo(5)),
        today(),
        (_) => const ChallengeDayInput(logged: true, value: 40),
      );
      expect(done.finished, isTrue);
      expect(done.won, isTrue);
      expect(done.ring, 1);
    });
  });

  group('uit het dagboek', () {
    test('vezels, vrije suikers en eiwit per dag', () {
      final s = newState();
      final fiber = s.addChallenge(builtinChallenges.firstWhere((t) => t.id == 'fiber30'), daysAgo(2));
      final sugar = s.addChallenge(builtinChallenges.firstWhere((t) => t.id == 'sugar_week'), daysAgo(2));
      final protein = s.addChallenge(builtinChallenges.firstWhere((t) => t.id == 'protein10of14'), daysAgo(2));
      log(s, daysAgo(2), fiberBar, 300); // 30 g vezels
      log(s, daysAgo(2), candy, 20); // 10 g vrije suikers
      log(s, daysAgo(1), fiberBar, 100); // 10 g vezels
      log(s, daysAgo(1), candy, 80); // 40 g vrije suikers
      final goal = s.targetsForDate(daysAgo(1))['protein']!.goal!;
      log(s, daysAgo(1), shake, goal * 1.25); // precies het doel (80 g eiwit per 100 g)
      log(s, today(), fiberBar, 50);

      final pf = s.challengeProgressOf(fiber);
      expect(pf.statuses.take(3), [ChallengeDayStatus.met, ChallengeDayStatus.missed, ChallengeDayStatus.open]);
      expect(pf.todayInput!.value, closeTo(5, 1e-6));
      expect(challengeTodayText(pf), '5 g of 30 g today');

      final ps = s.challengeProgressOf(sugar);
      expect(ps.statuses.take(3), [ChallengeDayStatus.met, ChallengeDayStatus.missed, ChallengeDayStatus.open]);

      final pp = s.challengeProgressOf(protein);
      expect(pp.statuses.take(3), [ChallengeDayStatus.missed, ChallengeDayStatus.met, ChallengeDayStatus.open]);
    });

    test('porties groenten: 80 g per portie, peulvruchten hoogstens één', () {
      final s = newState();
      final broccoli = s.foods.byRef('ciqual:20057')!;
      final lentils = s.foods.byRef('mvt:06.105')!;
      final c = s.addChallenge(builtinChallenges.firstWhere((t) => t.id == 'veg5'), today());
      log(s, today(), broccoli, 240); // 3 porties
      log(s, today(), lentils, 300); // telt als 1
      expect(s.challengeProgressOf(c).todayInput!.value, closeTo(4, 1e-6));
      expect(s.challengeProgressOf(c).statusOn(today()), ChallengeDayStatus.open);
      log(s, today(), broccoli, 80);
      expect(s.challengeProgressOf(c).statusOn(today()), ChallengeDayStatus.met);
    });
  });

  group('alleen voor jezelf', () {
    test('werkt zonder account en zonder server', () {
      final s = newState();
      final ch = s.addChallenge(builtinChallenges.first, today());
      expect(ch.group, isFalse);
      expect(s.challenges.single.id, ch.id);
      expect(s.activeChallenges, hasLength(1));
      log(s, today(), fiberBar, 400);
      expect(s.challengeProgressOf(ch).met, 1);
      s.removeChallenge(ch.id);
      expect(s.challenges, isEmpty);
    });

    test('bewaard in de instellingen (gaat mee naar je andere toestellen)', () {
      final s = newState();
      s.addChallenge(builtinChallenges.first, today());
      expect(s.user.setting('challenges')?['list'], hasLength(1));
      // Een kapotte rij breekt de lijst niet
      s.user.setSetting('challenges', {
        'list': [
          {'id': 1},
          ...(s.user.setting('challenges')!['list'] as List),
        ],
      });
      expect(s.challenges, hasLength(1));
    });
  });

  group('schermen', () {
    Widget wrap(AppState s, Widget child) {
      return MultiProvider(
        providers: [ChangeNotifierProvider.value(value: s)],
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      );
    }

    testWidgets('paneel: lopend met ring, nieuw starten zonder account, afgelopen met badge', (tester) async {
      final s = newState();
      const short = ChallengeTemplate(id: 'custom', nutrient: 'fiber', rule: ChallengeRule.min, amount: 30, days: 2, need: 1);
      s.addChallenge(short, daysAgo(4));
      log(s, daysAgo(4), fiberBar, 300);
      tester.view.physicalSize = const Size(500, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(wrap(s, const ChallengesPanel()));
      expect(find.text('Challenges'), findsOneWidget);
      expect(find.text('Finished'), findsOneWidget);
      expect(find.byIcon(Icons.workspace_premium_rounded), findsOneWidget);

      await tester.tap(find.text('New'));
      await tester.pumpAndSettle();
      expect(find.textContaining('friends'), findsNothing);
      await tester.tap(find.text('A week under 25 g free sugars'));
      await tester.pump();
      await tester.ensureVisible(find.text('Start challenge'));
      await tester.tap(find.text('Start challenge'));
      await tester.pumpAndSettle();
      expect(s.activeChallenges.single.template.id, 'sugar_week');
      expect(find.byType(ChallengeRing), findsOneWidget);
      expect(find.text('Nothing logged yet today'), findsOneWidget);
    });

    testWidgets('Vandaag: een regel per lopende uitdaging', (tester) async {
      final s = newState();
      final c = s.addChallenge(builtinChallenges.first, daysAgo(1));
      s.addChallenge(builtinChallenges[1], today().add(const Duration(days: 1))); // nog niet begonnen: niet tonen
      log(s, today(), fiberBar, 320);
      await tester.pumpWidget(wrap(s, const ChallengeTodayStrip()));
      expect(find.byKey(ValueKey('challenge-today-${c.id}')), findsOneWidget);
      expect(find.textContaining('Done today'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(find.text('1/30'), findsOneWidget);
    });
  });
}

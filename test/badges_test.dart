import 'package:flutter_test/flutter_test.dart';
import 'package:macromatrix/nutrition/badges.dart';
import 'package:macromatrix/nutrition/levels.dart';

String _day(int i) {
  final d = DateTime(2026, 1, 1 + i);
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

void main() {
  test('badges uit dagen en level', () {
    final days = {for (var i = 0; i < 31; i++) _day(i): DayStat(score: i == 3 ? 97 : 80, vitD: true, fiber: i < 10, omega: i < 7)};
    final level = levelFromScores({for (final k in days.keys) k: days[k]!.score});
    final v = badgeValues(days: days, level: level, today: DateTime(2026, 2, 1));
    final t = badgeTiers(v);
    expect(v['streak'], 31);
    expect(t['days'], 2, reason: '31 dagen: zilver (30)');
    expect(t['streak'], 2);
    expect(t['perfect'], 1);
    expect(t['vitd'], 2);
    expect(t['fiber'], 1, reason: '10 dagen: brons (7)');
    expect(t['omega'], 2, reason: '7 op rij');
    expect(t.containsKey('wins'), isFalse, reason: 'geen battlebadges meer');
    expect(showcaseOf([], t).length, 3);
    expect(showcaseOf(['fiber'], t).first, 'fiber');
    expect(decodeShowcase(encodeShowcase(['streak', 'fiber'], t)), [('streak', 2), ('fiber', 1)]);
  });

  test('variatie, eiwit, perfecte weken en scans', () {
    final days = {
      for (var i = 0; i < 14; i++) _day(4 + i): DayStat(score: 92, protein: i < 7, foods: {'f$i', 'f${i + 1}'}),
    };
    final t = badgeTiers(badgeValues(days: days, level: levelFromScores({}), scanned: 12, today: DateTime(2026, 1, 20)));
    expect(t['variety'], 0, reason: '15 verschillende producten');
    expect(t['protein'], 1);
    expect(t['perfectweek'], 1, reason: '2 volle weken boven 90');
    expect(t.containsKey('social'), isFalse);
    expect(t['scanner'], 2);
  });
}

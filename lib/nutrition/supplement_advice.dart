/// Supplementen veilig gebruiken: of al je supplementen samen onder de veilige bovengrens (EFSA) blijven.
library;

import '../i18n.dart';
import 'nutrients.dart';
import 'supplements.dart';

enum AdviceKind {
  /// Je neemt te veel.
  warning,
}

class SupplementAdvice {
  const SupplementAdvice(this.kind, this.title, this.text, {this.nutrient});
  final AdviceKind kind;
  final String title, text;

  /// Voedingsstof waarover het advies gaat (bv. 'vit_d').
  final String? nutrient;
}

/// Naam van een voedingsstof midden in een zin: "Vitamine D" wordt "vitamine D", "B6 (pyridoxine)" blijft "B6 …".
String _inSentence(String name) => name
    .split(' ')
    .map((w) => w.contains(RegExp(r'\d')) || (w.length == 1 && w == w.toUpperCase()) || w == w.toUpperCase() ? w : w.toLowerCase())
    .join(' ');

/// Veilige bovengrenzen per dag voor wat uit supplementen komt (EFSA; magnesium: alleen supplementen, 250 mg).
const supplementUpperLimits = <String, double>{
  'vit_d': 100,
  // Alleen voorgevormd retinol: bètacaroteen heeft geen bovengrens (zie supplementRetinol)
  'retinol': 3000,
  'vit_e': 300,
  'b3': 900,
  'b6': 12,
  'b9': 1000,
  'calcium': 2500,
  'magnesium': 250,
  'zinc': 25,
  // EFSA 2024: veilige inname 40 mg per dag
  'iron': 40,
  'iodine': 600,
  'selenium': 255,
  'copper': 5,
};

/// Wat al je supplementen samen per dag geven, per voedingsstof.
Map<String, double> supplementTotals(List<Supplement> list) {
  final out = <String, double>{};
  for (final s in list) {
    for (final e in withSupplementRetinol(s.nutrients, s.name).entries) {
      if (e.key == 'energy') continue;
      out[e.key] = (out[e.key] ?? 0) + e.value;
    }
  }
  return out;
}

/// Waarschuwingen voor je supplementen: per voedingsstof boven de veilige bovengrens.
List<SupplementAdvice> supplementAdvice({required List<Supplement> supplements}) {
  final totals = supplementTotals(supplements);
  final out = <SupplementAdvice>[];
  String amount(String k) => '${fmtGrouped(totals[k] ?? 0)} ${nutrientByKey[k]?.unit ?? ''}';
  for (final e in supplementUpperLimits.entries) {
    final total = totals[e.key] ?? 0;
    if (total <= e.value) continue;
    final n = nutrientByKey[e.key];
    if (n == null) continue;
    final from = [
      for (final s in supplements)
        if ((s.nutrients[e.key] ?? 0) > 0) s.name,
    ];
    final name = _inSentence(n.name);
    out.add(
      SupplementAdvice(
        AdviceKind.warning,
        tr('${n.name}: too much', '${n.name}: te veel'),
        tr(
          'Your supplements together give ${amount(e.key)} $name a day, above the safe upper limit of ${fmtGrouped(e.value)} ${n.unit}${from.length > 1 ? ' (${from.join(', ')})' : ''}. Leave one out or take a lower dose.',
          'Je supplementen samen geven ${amount(e.key)} $name per dag, boven de veilige bovengrens van ${fmtGrouped(e.value)} ${n.unit}${from.length > 1 ? ' (${from.join(', ')})' : ''}. Laat er één weg of neem een lagere dosis.',
        ),
        nutrient: e.key,
      ),
    );
  }
  return out;
}

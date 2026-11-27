/// Bouwstenen van het ontwerpsysteem: kaart, kop, statusvorm, bereikbalk, segmentknop, chips en labels.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/food.dart';
import '../../nutrition/insights.dart';
import '../../nutrition/targets.dart';
import '../theme.dart';
import '../../i18n.dart';

final _ints = <String, NumberFormat>{};

/// Geheel getal met duizendtallen volgens de taal (2,042 of 2.042).
String fmtInt(num v) => _ints.putIfAbsent(appLocale, () => NumberFormat.decimalPattern(appLocale)).format(v.round());

/// Getal met hoogstens [d] decimalen en duizendtallen, met punt (Engels) of komma (Nederlands). Alleen om te tonen.
String fmtDec(num v, [int d = 1]) => fmtGrouped(v, d);

/// Korte weekdagnamen, maandag eerst, altijd twee letters zodat geen twee dagen hetzelfde lijken
/// ("Z" voor zaterdag en zondag): ma di wo do vr za zo, of Mo Tu We Th Fr Sa Su.
List<String> get weekdayShort => isNl ? const ['ma', 'di', 'wo', 'do', 'vr', 'za', 'zo'] : const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];

/// Verschil met teken ("+250", "−1,022"), en gewoon "0" als het afgerond niets is (geen "−0").
String fmtSigned(num v) {
  final r = v.round();
  if (r == 0) return '0';
  return '${r > 0 ? '+' : '−'}${fmtInt(r.abs())}';
}

/// Percentage zonder decimalen. Boven 999% staat er ">999%" (een uitschieter gaf "44094%"). Rondt niet naar 100% als je er nog net niet bent (99,6% blijft 99%), en
/// niet naar 0% als er toch iets is (0,4% wordt 1%): anders lijkt een doel gehaald of een inname nul terwijl dat niet zo is.
String fmtPct(double fraction) {
  final pct = (fraction * 100).round();
  if (fraction < 1 && pct >= 100) return '99%';
  if (fraction > 0 && pct == 0) return '1%';
  if (pct > 999) return '>999%';
  return '$pct%';
}

/// Inhoud niet breder dan een gsm-kolom op grote schermen.
class Narrow extends StatelessWidget {
  const Narrow({super.key, required this.child, this.maxWidth = 760});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// Vanaf deze vensterbreedte krijgt de app een pc-indeling: een zijbalk met namen, en schermen in kolommen.
const desktopWidth = 1000.0;

/// Pc-indeling (zie [desktopWidth])?
bool isDesktop(BuildContext context) => MediaQuery.sizeOf(context).width >= desktopWidth;

/// Vanaf deze breedte van de inhoud zetten schermen kaarten naast elkaar.
const twoColumnWidth = 940.0;

/// Breedste inhoud op een pc: ruim genoeg voor twee of drie kolommen, maar niet uitgerekt op een ultrabreed scherm.
const wideMaxWidth = 1280.0;

/// Twee kolommen naast elkaar als er plaats is (pc), anders [left] boven [right].
class SplitColumns extends StatelessWidget {
  const SplitColumns({super.key, required this.left, required this.right, this.gap = 10, this.leftFlex = 1, this.rightFlex = 1});
  final List<Widget> left, right;
  final double gap;
  final int leftFlex, rightFlex;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => c.maxWidth >= twoColumnWidth
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: leftFlex,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: left),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: rightFlex,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: right),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...left,
              SizedBox(height: gap),
              ...right,
            ],
          ),
  );
}

/// Kaart: wit vlak, dunne lijn, ronde hoeken (20) en een zachte schaduw.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(18, 16, 18, 16),
    this.shadow = true,
    this.onTap,
    this.color,
    this.borderColor,
    this.radius = 20,
    this.dashed = false,
    this.hero = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool shadow;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final double radius;

  /// Gestippelde rand zonder vulling, voor iets wat nog leeg is.
  final bool dashed;

  /// De belangrijkste kaart van een scherm: een koraal gloed linksboven en een rand die vanuit die hoek koraal kleurt
  /// (de "In Focus"-kaart van PulseMatrix). Eén per scherm.
  final bool hero;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    Widget body = Padding(padding: padding, child: child);
    // Altijd een eigen (doorzichtige) Material: anders vallen tikeffecten van lijstregels in de kaart weg achter de achtergrond
    body = Material(
      type: MaterialType.transparency,
      child: onTap == null ? body : InkWell(onTap: onTap, customBorder: shape, child: body),
    );
    if (dashed) {
      return CustomPaint(
        painter: _DashedBorder(color: borderColor ?? p.lineStrong, radius: radius),
        child: body,
      );
    }
    // Matrix-thema in het donker: haarlijnrand die bovenaan oplicht en een vulling die naar onder iets donkerder
    // wordt (zoals de kaarten van PulseMatrix). Een eigen kleur of rand blijft vlak.
    if (hero) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      final r = BorderRadius.circular(radius);
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              p.brand.withValues(alpha: dark ? 0.55 : 0.45),
              p.ink.withValues(alpha: 0.08),
              p.ink.withValues(alpha: dark ? 0.03 : 0.07),
            ],
            stops: const [0, 0.35, 1],
          ),
          borderRadius: r,
          boxShadow: shadow ? p.shadow : null,
        ),
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: p.fill == null ? p.surface : null,
              gradient: p.fill == null ? null : LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: p.fill!),
              borderRadius: BorderRadius.circular(radius - 1),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius - 1),
                gradient: RadialGradient(
                  center: const Alignment(-1.1, -1.2),
                  radius: 1.1,
                  colors: [
                    p.brand.withValues(alpha: dark ? 0.16 : 0.08),
                    p.brand.withValues(alpha: 0),
                  ],
                ),
              ),
              child: body,
            ),
          ),
        ),
      );
    }
    final frame = p.frame;
    if (frame != null && color == null && borderColor == null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: frame, stops: const [0, 0.4, 1]),
          borderRadius: BorderRadius.circular(radius),
          boxShadow: shadow ? p.shadow : null,
        ),
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: p.fill == null ? p.surface : null,
              gradient: p.fill == null ? null : LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: p.fill!),
              borderRadius: BorderRadius.circular(radius - 1),
            ),
            child: body,
          ),
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? p.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? p.line),
        boxShadow: shadow ? p.shadow : null,
      ),
      child: body,
    );
  }
}

class _DashedBorder extends CustomPainter {
  _DashedBorder({required this.color, required this.radius});
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius((Offset.zero & size).deflate(0.5), Radius.circular(radius));
    final path = Path()..addRRect(rrect);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, math.min(d + 4, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color || old.radius != radius;
}

/// Titel van een kaart, met rechts optioneel een getal of knop.
class PanelTitle extends StatelessWidget {
  const PanelTitle(this.title, {super.key, this.trailing, this.subtitle});
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: p.ink),
              ),
              if (subtitle != null) Text(subtitle!, style: TextStyle(fontSize: 12, color: p.ink3)),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// [StatTile]s naast elkaar, even breed en even hoog.
class StatTiles extends StatelessWidget {
  const StatTiles(this.tiles, {super.key});
  final List<StatTile> tiles;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, t) in tiles.indexed) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: t)],
      ],
    ),
  );
}

/// Klein bovenschrift in hoofdletters (mono), bv. "VRIJDAG · WEEK 42".
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    // Mono met ruime spatiëring, zoals de microlabels van PulseMatrix
    style: TextStyle(fontFamily: kMono, fontSize: 10.5, fontWeight: FontWeight.w500, letterSpacing: 1.5, color: color ?? context.pal.ink3),
  );
}

/// Kop bovenaan een hoofdscherm: bovenschrift, grote titel en rechts knoppen.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, this.eyebrow, required this.title, this.trailing, this.titleBadge});
  final String? eyebrow;
  final String title;
  final Widget? trailing;

  /// Iets naast de titel, bv. je reeks.
  final Widget? titleBadge;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (eyebrow != null) ...[Eyebrow(eyebrow!), const SizedBox(height: 4)],
              Row(
                children: [
                  Flexible(
                    child: Text(title, style: Theme.of(context).textTheme.headlineMedium, overflow: TextOverflow.ellipsis),
                  ),
                  if (titleBadge != null) ...[const SizedBox(width: 10), titleBadge!],
                ],
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Minimale tikzone voor kleine knoppen (richtlijn: 44–48 px). De knop zelf blijft even groot en
/// staat in het midden; een tik in de doorzichtige rand telt ook.
const double kMinTapTarget = 44;

class _HitArea extends StatelessWidget {
  const _HitArea({required this.size, required this.onTap, required this.child});
  final double size;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (size >= kMinTapTarget) return child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: onTap,
      child: SizedBox(
        width: kMinTapTarget,
        height: kMinTapTarget,
        child: Center(child: child),
      ),
    );
  }
}

/// Ronde knop met een icoon en een dunne rand (40 × 40, tikzone minstens 44 × 44).
class SquareButton extends StatelessWidget {
  const SquareButton({super.key, required this.icon, required this.onPressed, required this.tooltip, this.filled = false, this.size = 40});
  final IconData icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final bool filled;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return _HitArea(
      size: size,
      onTap: onPressed,
      child: Tooltip(
        message: tooltip,
        child: Material(
          // Rond, grafiet met een haarlijn (de icoonknoppen van PulseMatrix)
          color: filled ? p.ink : p.surface2,
          shape: CircleBorder(side: filled ? BorderSide.none : BorderSide(color: p.lineStrong)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(icon, size: size >= 46 ? 22 : 18, color: filled ? p.bg : (onPressed == null ? p.ink3 : p.ink)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Status als vorm én kleur, zodat het ook zonder kleurenzicht leesbaar is:
/// tekort = open ring, op doel = volle stip, te veel = driehoek.
class StatusMark extends StatelessWidget {
  const StatusMark(this.level, {super.key, this.size = 9});
  final Level level;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(painter: _MarkPainter(level, context.pal)),
  );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.level, this.p);
  final Level level;
  final Palette p;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final c = size.center(Offset.zero);
    switch (level) {
      case Level.low:
        canvas.drawCircle(
          c,
          s / 2 - s * 0.11,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = s * 0.22
            ..color = p.lowFill,
        );
      case Level.ok:
        canvas.drawCircle(c, s / 2, Paint()..color = p.okFill);
      case Level.high:
        final path = Path()
          ..moveTo(c.dx, 0)
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close();
        canvas.drawPath(path, Paint()..color = p.highFill);
      case Level.none:
        canvas.drawCircle(c, s / 2, Paint()..color = p.lineStrong);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.level != level || old.p != p;
}

extension LevelColors on Palette {
  Color fillOf(Level l) => switch (l) {
    Level.low => lowFill,
    Level.ok => okFill,
    Level.high => highFill,
    Level.none => lineStrong,
  };
  Color softOf(Level l) => switch (l) {
    Level.low => lowSoft,
    Level.ok => okSoft,
    Level.high => highSoft,
    Level.none => sunken,
  };
  Color textOf(Level l) => switch (l) {
    Level.low => low,
    Level.ok => ok,
    Level.high => high,
    Level.none => ink3,
  };
}

/// Bereikbalk: loopt tot 150% van het doel; het streepje staat op het doel, de rode zone begint bij de
/// bovengrens (of bij het maximum als de stof alleen een limiet heeft). Boven 150% komt er een donkere
/// staart aan het eind, die breder wordt naarmate de overschrijding groter is.
class RangeBar extends StatelessWidget {
  const RangeBar({super.key, required this.amount, required this.target, this.height = 8, this.neutral = false});
  final double amount;
  final Target? target;
  final double height;

  /// Eén product in plaats van een dag: "nog niet gehaald" krijgt geen waarschuwingskleur.
  final bool neutral;

  /// Breedte van de overloopstaart: ×1 (net boven 150%) = 5% van de balk, elke verdubbeling 5% meer, max 30%.
  static double overflowTailWidth(double over, double width) =>
      (width * 0.05 * (1 + math.log(math.max(1, over)) / math.ln2)).clamp(4.0, math.max(4.0, width * 0.3));

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = target;
    final ref = t?.goal ?? t?.upper;
    if (t == null || ref == null || ref <= 0) return SizedBox(height: height);
    final scale = ref * 1.5;
    final level = levelOf(amount, t);
    final limit = t.upper;
    // Neutraal is inkt, geen merkkleur: koraal zou als waarschuwing lezen
    final fill = neutral && level != Level.high ? p.ink2 : p.fillOf(level);
    return SizedBox(
      height: height + 6,
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          final r = Radius.circular(height / 2);
          return Stack(
            alignment: Alignment.centerLeft,
            clipBehavior: Clip.none,
            children: [
              Container(
                height: height,
                decoration: BoxDecoration(color: p.track, borderRadius: BorderRadius.all(r)),
              ),
              if (limit != null && limit < scale)
                Positioned(
                  left: w * limit / scale,
                  right: 0,
                  top: 3,
                  bottom: 3,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: p.highSoft,
                      borderRadius: BorderRadius.horizontal(right: r),
                    ),
                  ),
                ),
              Container(
                width: w * math.min(1, amount / scale),
                height: height,
                decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.all(r)),
              ),
              // Boven 150% loopt de balk niet verder; een donkere staart die groeit met de overschrijding
              // houdt 150%, 300% en 1000% toch uit elkaar.
              if (amount > scale)
                Positioned(
                  right: 0,
                  top: 3,
                  bottom: 3,
                  width: overflowTailWidth(amount / scale, w),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      // Rood alleen bij "te veel" (isTooMuch), dezelfde regel als de score; zonder maximum neutraal
                      color: isTooMuch(amount, t) ? p.high : p.ink2,
                      borderRadius: BorderRadius.horizontal(right: r),
                    ),
                  ),
                ),
              Positioned(
                left: w / 1.5 - 1,
                top: 0,
                bottom: 0,
                child: Container(
                  width: 2,
                  decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(1)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Eenvoudige voortgangsbalk (macro's, deel van het geheel).
class Bar extends StatelessWidget {
  const Bar({super.key, required this.fraction, required this.color, this.height = 6, this.track});
  final double fraction;
  final Color color;
  final double height;
  final Color? track;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height / 2),
    child: SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: track ?? context.pal.track),
          FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: fraction.clamp(0, 1).toDouble(),
            child: DecoratedBox(
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(height / 2)),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Verdeling van de energie over eiwit, koolhydraten, vet en alcohol (grijs) als dunne gestapelde balk.
class MacroSplitBar extends StatelessWidget {
  const MacroSplitBar(this.split, {super.key, this.height = 4, this.width});
  final (double, double, double, double)? split;
  final double height;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = split;
    final bar = s == null
        ? Container(
            height: height,
            decoration: BoxDecoration(color: p.track, borderRadius: BorderRadius.circular(height / 2)),
          )
        : ClipRRect(
            borderRadius: BorderRadius.circular(height / 2),
            child: SizedBox(
              height: height,
              child: Row(
                children: [
                  for (final (f, c) in [(s.$1, p.protein), (s.$2, p.carbs), (s.$3, p.fat), (s.$4, p.ink3)])
                    if (f > 0.005)
                      Expanded(
                        flex: math.max(1, (f * 1000).round()),
                        child: Container(color: c, margin: const EdgeInsets.only(right: 1.5)),
                      ),
                ],
              ),
            ),
          );
    return width == null ? bar : SizedBox(width: width, child: bar);
  }
}

/// Segmentknop in ontwerpstijl: verzonken spoor, het gekozen segment ligt er wit bovenop.
class Segmented<T> extends StatelessWidget {
  const Segmented({super.key, required this.items, required this.selected, required this.onChanged, this.height = 34, this.fontSize = 13});
  final List<(T, String)> items;
  final T selected;
  final ValueChanged<T> onChanged;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.sunken,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.line),
      ),
      child: Row(
        children: [
          for (final (value, label) in items)
            Expanded(
              child: Semantics(
                selected: value == selected,
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(value),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    height: height,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      // De gekozen optie staat duidelijk af tegen de donkere achtergrond (ook in donkere modus)
                      // Zoals de tabbladen van PulseMatrix: het gekozen vak een tint lichter, zonder rand
                      color: value == selected ? (dark ? const Color(0xFF1D1E23) : p.surface) : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      boxShadow: value == selected && !dark ? const [BoxShadow(color: Color(0x14000000), blurRadius: 2, offset: Offset(0, 1))] : null,
                    ),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: fontSize,
                        fontWeight: value == selected ? FontWeight.w600 : FontWeight.w500,
                        color: value == selected ? p.ink : p.ink3,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Ronde keuzechip: gekozen = inkt, anders wit met een dunne rand.
class PillChip extends StatelessWidget {
  const PillChip({super.key, required this.label, required this.selected, required this.onTap, this.check = false, this.height = 32});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Vinkje tonen als hij gekozen is (voor meerkeuze).
  final bool check;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? p.ink : Colors.transparent,
        // In het donker een rand met genoeg contrast, anders is een niet-gekozen chip onzichtbaar (N93)
        // Hoeken van 10 zoals de keuzeknoppen van PulseMatrix
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: selected ? p.ink : (Theme.of(context).brightness == Brightness.dark ? chipEdgeDark : p.lineStrong)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Plaats voor het vinkje altijd vrijhouden, anders verspringt de chip (en de rest van de rij) bij een tik
                if (check) ...[Icon(Icons.check_rounded, size: 14, color: selected ? p.bg : Colors.transparent), const SizedBox(width: 5)],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: selected ? FontWeight.w600 : FontWeight.w500, color: selected ? p.bg : p.ink2),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Herkomst als klein label: land van de databank, OFF voor merkproducten, een icoon voor eigen producten.
class SourceBadge extends StatelessWidget {
  const SourceBadge(this.source, {super.key});
  final FoodSource source;

  static String? codeOf(FoodSource s) => switch (s) {
    FoodSource.ciqual => 'FR',
    FoodSource.slv => 'SE',
    FoodSource.mvt => 'NO',
    FoodSource.frida => 'DK',
    FoodSource.cofid => 'UK',
    FoodSource.bls => 'DE',
    FoodSource.fineli => 'FI',
    FoodSource.nevo => 'NL',
    FoodSource.usda => 'US',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final code = codeOf(source);
    return Tooltip(
      message: source.labelWithCountry,
      child: Container(
        height: 22,
        constraints: const BoxConstraints(minWidth: 30),
        padding: const EdgeInsets.symmetric(horizontal: 5),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: p.lineStrong),
        ),
        child: code != null
            ? Text(
                code,
                style: TextStyle(fontFamily: kMono, fontSize: 10, fontWeight: FontWeight.w500, letterSpacing: 0.8, color: p.ink2),
              )
            : Icon(
                switch (source) {
                  FoodSource.recipe => Icons.soup_kitchen_outlined,
                  FoodSource.off => Icons.sell_outlined,
                  _ => Icons.edit_note_rounded,
                },
                size: 15,
                color: p.ink2,
              ),
      ),
    );
  }
}

enum TagKind { gap, warn, neutral }

/// Klein label bij een zoekresultaat: wat het toevoegt aan je tekorten, een waarschuwing of een feit.
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.kind = TagKind.neutral});
  final String text;
  final TagKind kind;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (bg, fg) = switch (kind) {
      TagKind.gap => (p.lowSoft, p.low),
      TagKind.warn => (p.highSoft, p.high),
      TagKind.neutral => (Colors.transparent, p.ink2),
    };
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      // Zacht vlak met een haarlijn in dezelfde kleur, neutraal alleen omlijnd (de labels van PulseMatrix)
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: kind == TagKind.neutral ? p.lineStrong : fg.withValues(alpha: 0.3)),
      ),
      child: Center(
        widthFactor: 1,
        child: Text(
          text,
          style: numStyle(11, weight: FontWeight.w500, color: fg),
        ),
      ),
    );
  }
}

/// Uitleg bij een grafiek: klein kleurstaal en tekst.
class LegendItem extends StatelessWidget {
  const LegendItem({super.key, required this.swatch, required this.label});
  final Widget swatch;
  final String label;

  static Widget box(Color c, {double w = 8, double h = 8, Color? border, double radius = 2}) => Container(
    width: w,
    height: h,
    decoration: BoxDecoration(
      color: c,
      borderRadius: BorderRadius.circular(radius),
      border: border == null ? null : Border.all(color: border),
    ),
  );

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      swatch,
      const SizedBox(width: 6),
      // Een lang label mag op een smal scherm naar de volgende regel
      Flexible(
        child: Text(label, style: TextStyle(fontSize: 11.5, color: context.pal.ink2)),
      ),
    ],
  );
}

/// Klein vak met een label en een getal (bv. "7-daags gem. 340 mg"), eventueel met een korte regel eronder (bv. een
/// trendpijltje). [large]: een groter getal op een lichte tegel, zoals de kerngetallen in het weekrapport.
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.boxed = true, this.sub, this.subColor, this.large = false});
  final String label;
  final String value;
  final bool boxed;
  final String? sub;
  final Color? subColor;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Twee regels: een smalle tegel breekt het label tussen woorden in plaats van het af te knippen ("7-daags ge…").
        // Gewone Geist, zoals de tegellabels van PulseMatrix ("Resting HR")
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: large ? 1.25 : null, color: p.ink3),
        ),
        SizedBox(height: large ? 3 : 2),
        if (large)
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: numStyle(17, color: p.ink)),
          )
        else
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: numStyle(boxed ? 15 : 17)),
        if (sub != null)
          Text(
            sub!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, height: 1.25, color: subColor ?? p.ink3),
          ),
      ],
    );
    if (!boxed) return content;
    return Panel(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9), radius: 14, shadow: false, child: content);
  }
}

/// Plus-min-knoppen rond een getal. Ingedrukt houden herhaalt: na 400 ms elke 90 ms, na 1,5 s sneller (P19).
class StepButton extends StatefulWidget {
  const StepButton({super.key, required this.icon, required this.onTap, required this.tooltip, this.size = 32});
  final IconData icon;
  final VoidCallback? onTap;
  final String tooltip;
  final double size;

  static const repeatDelay = Duration(milliseconds: 400);
  static const repeatInterval = Duration(milliseconds: 90);
  static const fastAfter = Duration(milliseconds: 1500);
  static const fastInterval = Duration(milliseconds: 40);

  @override
  State<StepButton> createState() => _StepButtonState();
}

class _StepButtonState extends State<StepButton> {
  Timer? _timer;
  Offset? _down;

  /// Deze druk heeft al herhaald: de tik bij het loslaten telt dan niet nog eens.
  bool _repeated = false;

  void _start(PointerDownEvent e) {
    _stop();
    _repeated = false;
    if (widget.onTap == null) return;
    _down = e.position;
    _timer = Timer(StepButton.repeatDelay, () {
      _fire();
      // Aantal gewone herhalingen tot het sneller gaat (tellen, geen klok: werkt ook in tests)
      final slowTicks = (StepButton.fastAfter - StepButton.repeatDelay).inMilliseconds ~/ StepButton.repeatInterval.inMilliseconds;
      _timer = Timer.periodic(StepButton.repeatInterval, (t) {
        _fire();
        if (t.tick >= slowTicks) {
          t.cancel();
          _timer = Timer.periodic(StepButton.fastInterval, (_) => _fire());
        }
      });
    });
  }

  void _fire() {
    if (!mounted || widget.onTap == null) return _stop();
    _repeated = true;
    widget.onTap!();
  }

  void _move(PointerMoveEvent e) {
    // Weggeschoven (bv. scrollen, meer dan de gewone aanraakdrempel van 18 px): niet blijven herhalen
    if (_down != null && (e.position - _down!).distance > 18) _stop();
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
    _down = null;
  }

  void _tap() {
    if (_repeated) return;
    widget.onTap?.call();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final size = widget.size;
    final onTap = widget.onTap == null ? null : _tap;
    return Listener(
      onPointerDown: _start,
      onPointerMove: _move,
      onPointerUp: (_) => _stop(),
      onPointerCancel: (_) => _stop(),
      child: _HitArea(
        size: size,
        onTap: onTap,
        child: Tooltip(
          message: widget.tooltip,
          // Niet bij lang indrukken (dat herhaalt); met de muis verschijnt hij nog
          triggerMode: TooltipTriggerMode.manual,
          // Rond, zoals alle icoonknoppen (de knoppen van PulseMatrix)
          child: Material(
            color: p.surface2,
            shape: CircleBorder(side: BorderSide(color: p.lineStrong)),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: size,
                height: size,
                child: Icon(widget.icon, size: size >= 40 ? 18 : 15, color: p.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sectiekop buiten een kaart (bv. "Maaltijden  1.842 kcal").
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing});
  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600, letterSpacing: -0.4, color: p.ink),
            ),
          ),
          if (trailing != null)
            Text(
              trailing!,
              style: numStyle(12.5, weight: FontWeight.w400, color: p.ink3),
            ),
        ],
      ),
    );
  }
}

/// Weigeren en Aanvaarden onder een uitnodiging: twee knoppen van minstens 48 px hoog, Weigeren omlijnd (S14).
class AnswerButtons extends StatelessWidget {
  const AnswerButtons({super.key, required this.onDecline, required this.onAccept, this.acceptLabel});
  final VoidCallback onDecline, onAccept;

  /// Tekst op de hoofdknop (standaard Aanvaarden).
  final String? acceptLabel;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.end,
    children: [
      OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size(96, 48)),
        onPressed: onDecline,
        child: Text(tr('Decline', 'Weigeren')),
      ),
      const SizedBox(width: 12),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(96, 48)),
        onPressed: onAccept,
        child: Text(acceptLabel ?? tr('Accept', 'Aanvaarden')),
      ),
    ],
  );
}

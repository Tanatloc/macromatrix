import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../i18n.dart';
import '../../nutrition/challenges.dart';
import '../../state/app_state.dart';
import '../../state/challenge_days.dart';
import '../theme.dart';
import 'kit.dart';

DateTime _today() {
  final n = logicalNow();
  return DateTime(n.year, n.month, n.day);
}

String _date(DateTime d) => DateFormat('EEE d MMM', appLocale).format(d);

/// Wanneer een uitdaging begon of begint, gezien vanaf de dag waarin je zit ([today], logisch: tot 3 uur 's nachts
/// is het nog gisteren, zoals in je dagboek). Vlak na middernacht zei een uitnodiging "begonnen za 24 okt" terwijl
/// het al zondag was (SO-1); "vandaag" en "gisteren" kloppen met "Dag 1 van 30" eronder.
String challengeStartText(DateTime start, {DateTime? today}) {
  final t = today ?? _today();
  return switch (daysBetween(t, start)) {
    0 => tr('started today', 'vandaag begonnen'),
    -1 => tr('started yesterday', 'gisteren begonnen'),
    1 => tr('starts tomorrow', 'begint morgen'),
    < 0 => tr('started ${_date(start)}', 'begonnen ${_date(start)}'),
    _ => tr('starts ${_date(start)}', 'begint ${_date(start)}'),
  };
}

/// Uitleg hoe een uitdaging werkt.
String get challengeRules => tr(
  'A challenge is a daily rule you keep up for a number of days. '
      'Your app checks each day against your diary, on this device.',
  'Een uitdaging is een regel per dag die je een aantal dagen volhoudt. '
      'Je app controleert elke dag in je dagboek, op dit toestel.',
);

/// Hoe vandaag ervoor staat, in één korte zin ("18 of 30 g today", "Done today").
String challengeTodayText(ChallengeProgress p) {
  final t = p.challenge.template;
  final today = _today();
  if (!p.challenge.startedOn(today)) {
    return p.challenge.start == today.plusDays(1)
        ? tr('Starts tomorrow', 'Begint morgen')
        : tr('Starts ${_date(p.challenge.start)}', 'Begint ${_date(p.challenge.start)}');
  }
  final status = p.statusOn(today);
  final input = p.todayInput ?? ChallengeDayInput.empty;
  final value = fmtChallengeAmount(t.nutrient, input.value);
  final target = challengeTarget(t, input);
  final goal = target == null ? null : fmtChallengeAmount(t.nutrient, target);
  switch (status) {
    case ChallengeDayStatus.met:
      return tr('Done today ($value)', 'Vandaag gehaald ($value)');
    case ChallengeDayStatus.missed:
      return t.rule == ChallengeRule.max
          ? tr('Over the limit today ($value of max $goal)', 'Vandaag over de grens ($value van max. $goal)')
          : tr('Not made today', 'Vandaag niet gehaald');
    case ChallengeDayStatus.open:
    case ChallengeDayStatus.upcoming:
    case null:
      if (!input.logged) return tr('Nothing logged yet today', 'Vandaag nog niets gelogd');
      if (t.rule == ChallengeRule.max) return tr('$value of max $goal so far', 'Tot nu toe $value van max. $goal');
      if (goal == null) return tr('No goal set for this nutrient', 'Geen doel ingesteld voor deze voedingsstof');
      return tr('$value of $goal today', 'Vandaag $value van $goal');
  }
}

/// Kleur en icoon van de stand van vandaag.
(IconData, Color) _statusLook(BuildContext context, ChallengeDayStatus? s) {
  final pal = context.pal;
  return switch (s) {
    ChallengeDayStatus.met => (Icons.check_circle_rounded, pal.ok),
    ChallengeDayStatus.missed => (Icons.cancel_rounded, pal.high),
    _ => (Icons.radio_button_unchecked_rounded, pal.ink3),
  };
}

/// Ring met het aantal gehaalde dagen tegenover wat je moet halen.
class ChallengeRing extends StatelessWidget {
  const ChallengeRing({super.key, required this.progress, this.size = 56});
  final ChallengeProgress progress;
  final double size;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final color = progress.won ? pal.ok : (progress.lost ? pal.ink3 : pal.brand);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: progress.ring,
              strokeWidth: 5,
              backgroundColor: pal.track,
              color: color,
              strokeCap: StrokeCap.round,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${progress.met}', style: numStyle(size * 0.3, color: pal.ink, height: 1)),
              Text(
                '/${progress.need}',
                style: TextStyle(fontSize: size * 0.17, color: pal.ink3, height: 1.1),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Uitdagingen op het profiel: lopende uitdagingen met ring en stand van vandaag, en afgelopen uitdagingen met een
/// badge. Alles op dit toestel, zonder account.
class ChallengesPanel extends StatelessWidget {
  const ChallengesPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Builder(
      builder: (context) {
        final pal = context.pal;
        final today = _today();
        final all = s.challenges;
        final active = [
          for (final x in all)
            if (x.activeOn(today)) x,
        ]..sort((a, b) => a.start.compareTo(b.start));
        final finished = [
          for (final x in all)
            if (x.finishedOn(today)) x,
        ]..sort((a, b) => b.end.compareTo(a.end));
        return Panel(
          shadow: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PanelTitle(
                tr('Challenges', 'Uitdagingen'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: tr('How do challenges work?', 'Hoe werken uitdagingen?'),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.info_outline_rounded, size: 18, color: pal.ink3),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (d) => AlertDialog(
                          title: Text(tr('Challenges', 'Uitdagingen')),
                          content: Text(challengeRules),
                          actions: [TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Close', 'Sluiten')))],
                        ),
                      ),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(tr('New', 'Nieuw')),
                      onPressed: () => showNewChallengeSheet(context),
                    ),
                  ],
                ),
              ),
              for (final x in active) _ChallengeCard(key: ValueKey(x.id), challenge: x),
              if (active.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    tr(
                      'No challenge running. Start one, like 30 days of 30 g fiber.',
                      'Geen lopende uitdaging. Start er een, zoals 30 dagen 30 g vezels.',
                    ),
                    style: TextStyle(fontSize: 13, color: pal.ink3),
                  ),
                ),
              if (finished.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  tr('Finished', 'Afgelopen'),
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: pal.ink2),
                ),
                for (final x in finished.take(10)) _FinishedRow(key: ValueKey(x.id), challenge: x),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ChallengeCard extends StatelessWidget {
  const _ChallengeCard({super.key, required this.challenge});
  final Challenge challenge;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final s = context.read<AppState>();
    final p = s.challengeProgressOf(challenge);
    final today = _today();
    final day = p.dayNumber(today);
    final t = challenge.template;
    final status = p.statusOn(today);
    final (icon, color) = _statusLook(context, status);

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: pal.surface2,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: pal.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ChallengeRing(progress: p),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.name,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: pal.ink),
                    ),
                    Text(
                      [
                        if (day != null) tr('Day $day of ${t.days}', 'Dag $day van ${t.days}'),
                        if (t.need < t.days) tr('${t.need} days needed', '${t.need} dagen nodig'),
                      ].join(' · '),
                      style: TextStyle(fontSize: 12.5, color: pal.ink3),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(icon, size: 16, color: color),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            challengeTodayText(p),
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: pal.ink2),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<int>(
                key: Key('challenge-menu-${challenge.id}'),
                icon: Icon(Icons.more_vert_rounded, color: pal.ink3),
                itemBuilder: (_) => [PopupMenuItem(value: 1, child: Text(tr('Stop challenge', 'Uitdaging stoppen')))],
                onSelected: (v) async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (d) => AlertDialog(
                      title: Text(tr('Stop this challenge?', 'Deze uitdaging stoppen?')),
                      content: Text(tr('The challenge disappears from your list.', 'De uitdaging verdwijnt uit je lijst.')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Cancel', 'Annuleren'))),
                        FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Stop', 'Stoppen'))),
                      ],
                    ),
                  );
                  if (ok == true) s.removeChallenge(challenge.id);
                },
              ),
            ],
          ),
          if (p.won && !p.finished)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                tr('Goal reached! Every extra day is a bonus.', 'Doel gehaald! Elke extra dag is mooi meegenomen.'),
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: pal.ok),
              ),
            )
          else if (p.lost)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                tr('Out of reach this time, but every day you make still counts.', 'Deze keer niet meer haalbaar, maar elke gehaalde dag telt nog.'),
                style: TextStyle(fontSize: 12.5, color: pal.ink3),
              ),
            ),
        ],
      ),
    );
  }
}

class _FinishedRow extends StatelessWidget {
  const _FinishedRow({super.key, required this.challenge});
  final Challenge challenge;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final s = context.read<AppState>();
    final p = s.challengeProgressOf(challenge);
    final t = challenge.template;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Tooltip(
            message: p.won ? tr('Challenge completed', 'Uitdaging voltooid') : tr('Challenge finished', 'Uitdaging afgelopen'),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.won ? const Color(0x33E0A800) : pal.sunken),
              child: Icon(p.won ? Icons.workspace_premium_rounded : Icons.flag_outlined, size: 22, color: p.won ? const Color(0xFFE0A800) : pal.ink3),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: pal.ink),
                ),
                Text(
                  [
                    p.won ? tr('Completed', 'Voltooid') : tr('Not completed', 'Niet gehaald'),
                    tr('${p.met} of ${t.days} days', '${p.met} van ${t.days} dagen'),
                  ].join(' · '),
                  style: TextStyle(fontSize: 12, color: pal.ink3),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: tr('Remove from list', 'Uit de lijst halen'),
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close_rounded, size: 18, color: pal.ink3),
            onPressed: () => s.removeChallenge(challenge.id),
          ),
        ],
      ),
    );
  }
}

/// Een nieuwe uitdaging kiezen: een ingebouwd sjabloon of een eigen regel, en wanneer hij begint.
Future<void> showNewChallengeSheet(BuildContext context) =>
    showModalBottomSheet<void>(context: context, isScrollControlled: true, builder: (_) => const _NewChallengeSheet());

class _NewChallengeSheet extends StatefulWidget {
  const _NewChallengeSheet();

  @override
  State<_NewChallengeSheet> createState() => _NewChallengeSheetState();
}

class _NewChallengeSheetState extends State<_NewChallengeSheet> {
  String _pick = builtinChallenges.first.id;
  String _nutrient = 'fiber';
  ChallengeRule _rule = ChallengeRule.min;
  final _amount = TextEditingController(text: '25');
  final _days = TextEditingController(text: '14');
  final _need = TextEditingController();
  final _title = TextEditingController();
  bool _tomorrow = false;

  /// Gestart: dan mag het blad dicht zonder te vragen.
  bool _done = false;

  /// Iets ingevuld of gekozen dat verloren gaat bij sluiten?
  bool get _dirty =>
      (_pick == 'custom' &&
      (_nutrient != 'fiber' ||
          _rule != ChallengeRule.min ||
          _amount.text != '25' ||
          _days.text != '14' ||
          _need.text.isNotEmpty ||
          _title.text.isNotEmpty));

  /// Escape, de terugknop of naast het blad tikken met ingevulde velden: eerst vragen (S07).
  Future<void> _confirmClose() async {
    final nav = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Discard this challenge?', 'Deze uitdaging weggooien?')),
        content: Text(tr('What you filled in will be lost.', 'Wat je invulde, gaat verloren.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Keep editing', 'Verder invullen'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Discard', 'Weggooien'))),
        ],
      ),
    );
    if (ok == true && mounted) {
      setState(() => _done = true);
      nav.pop();
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _days.dispose();
    _need.dispose();
    _title.dispose();
    super.dispose();
  }

  double? _num(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.'));

  /// Het gekozen sjabloon, of null als de eigen regel nog niet klopt.
  ChallengeTemplate? get _template {
    if (_pick != 'custom') return builtinChallenges.firstWhere((t) => t.id == _pick);
    final days = _num(_days)?.round();
    final amount = _rule == ChallengeRule.goal ? 0.0 : _num(_amount);
    if (days == null || days < 1 || days > 90 || amount == null || amount < 0) return null;
    final need = _need.text.trim().isEmpty ? days : _num(_need)?.round();
    if (need == null || need < 1 || need > days) return null;
    final title = _title.text.trim();
    return ChallengeTemplate(
      id: 'custom',
      nutrient: _nutrient,
      rule: _rule,
      amount: amount,
      days: days,
      need: need,
      title: title.isEmpty ? null : title,
    );
  }

  void _start() {
    final t = _template;
    if (t == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final start = _today().plusDays(_tomorrow ? 1 : 0);
    context.read<AppState>().addChallenge(t, start);
    _done = true;
    Navigator.of(context).pop();
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(challengeStartedText(start))));
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final t = _template;

    Widget option(String id, String title, String sub) => RadioListTile<String>(
      value: id,
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(
        title,
        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: pal.ink),
      ),
      subtitle: Text(sub, style: TextStyle(fontSize: 12.5, color: pal.ink3)),
    );

    return PopScope(
      canPop: _done || !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmClose();
      },
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              children: [
                Text(
                  tr('New challenge', 'Nieuwe uitdaging'),
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: pal.ink),
                ),
                const SizedBox(height: 8),
                RadioGroup<String>(
                  groupValue: _pick,
                  onChanged: (v) => setState(() => _pick = v ?? _pick),
                  child: Column(
                    children: [
                      for (final b in builtinChallenges) option(b.id, b.name, '${tr('Every day', 'Elke dag')} ${b.dailyRule} · ${b.durationText}'),
                      option(
                        'custom',
                        tr('Your own challenge', 'Eigen uitdaging'),
                        tr('Pick a nutrient, a daily rule and how long', 'Kies een voedingsstof, een regel per dag en hoe lang'),
                      ),
                    ],
                  ),
                ),
                if (_pick == 'custom') ...[
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: _nutrient,
                    decoration: InputDecoration(labelText: tr('Nutrient', 'Voedingsstof'), isDense: true),
                    items: [for (final k in challengeNutrients) DropdownMenuItem(value: k, child: Text(challengeNutrientName(k)))],
                    onChanged: (v) => setState(() => _nutrient = v ?? _nutrient),
                  ),
                  const SizedBox(height: 10),
                  Segmented<ChallengeRule>(
                    height: 44,
                    items: [
                      (ChallengeRule.min, tr('At least', 'Minstens')),
                      (ChallengeRule.max, tr('At most', 'Hoogstens')),
                      (ChallengeRule.goal, tr('My goal', 'Mijn doel')),
                    ],
                    selected: _rule,
                    onChanged: (v) => setState(() => _rule = v),
                  ),
                  const SizedBox(height: 10),
                  // De hoeveelheid op een eigen regel, zodat geen enkel label afgekapt wordt ("Amount a d…": S07)
                  if (_rule != ChallengeRule.goal) ...[
                    TextField(
                      key: const Key('challenge-amount'),
                      controller: _amount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: tr('Per day', 'Per dag'),
                        suffixText: _nutrient == vegKey ? tr('portions', 'porties') : challengeNutrientUnit(_nutrient),
                        isDense: true,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _days,
                          keyboardType: TextInputType.number,
                          key: const Key('challenge-days'),
                          decoration: InputDecoration(labelText: tr('Days', 'Dagen'), isDense: true),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _need,
                          keyboardType: TextInputType.number,
                          key: const Key('challenge-need'),
                          decoration: InputDecoration(labelText: tr('Needed', 'Nodig'), hintText: _days.text, isDense: true),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _title,
                    maxLength: 60,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(labelText: tr('Name (optional)', 'Naam (mag leeg)'), counterText: '', isDense: true),
                  ),
                  if (t != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '${tr('Every day', 'Elke dag')} ${t.dailyRule} · ${t.durationText}',
                        style: TextStyle(fontSize: 12.5, color: pal.ink2),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        tr('Fill in an amount and 1 to 90 days.', 'Vul een hoeveelheid en 1 tot 90 dagen in.'),
                        style: TextStyle(fontSize: 12.5, color: pal.high),
                      ),
                    ),
                ],
                const SizedBox(height: 14),
                Text(
                  tr('Start', 'Begin'),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: pal.ink2),
                ),
                const SizedBox(height: 6),
                Segmented<bool>(
                  height: 44,
                  items: [(false, tr('Today', 'Vandaag')), (true, tr('Tomorrow', 'Morgen'))],
                  selected: _tomorrow,
                  onChanged: (v) => setState(() => _tomorrow = v),
                ),
                // Na middernacht maar voor het begin van de nieuwe dag: zeggen welke dag "Vandaag" is (SO-1)
                if (DateTime.now().day != logicalNow().day)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      tr(
                        'Until $dayStartHour:00 at night, today is still ${_date(_today())}, just like in your diary.',
                        'Tot $dayStartHour uur \'s nachts is vandaag nog ${_date(_today())}, net als in je dagboek.',
                      ),
                      key: const Key('challenge-start-night'),
                      style: TextStyle(fontSize: 12.5, color: pal.ink3),
                    ),
                  ),
                const SizedBox(height: 18),
                FilledButton(onPressed: t == null ? null : _start, child: Text(tr('Start challenge', 'Uitdaging starten'))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Op Vandaag: per lopende uitdaging één regel met hoe vandaag ervoor staat. Leest alleen het dagboek, dus geen
/// account of verbinding nodig.
class ChallengeTodayStrip extends StatelessWidget {
  const ChallengeTodayStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final today = _today();
    final list = [
      for (final c in s.activeChallenges)
        if (c.startedOn(today)) c,
    ];
    if (list.isEmpty) return const SizedBox.shrink();
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final c in list.take(3))
            () {
              final p = s.challengeProgressOf(c);
              final (icon, color) = _statusLook(context, p.statusOn(today));
              return Semantics(
                label: '${c.template.name}: ${challengeTodayText(p)}',
                excludeSemantics: true,
                child: Container(
                  key: ValueKey('challenge-today-${c.id}'),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: pal.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: pal.line),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 15, color: color),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '${c.template.name} · ${challengeTodayText(p)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: pal.ink2),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text('${p.met}/${p.need}', style: numStyle(12, color: pal.ink3)),
                    ],
                  ),
                ),
              );
            }(),
        ],
      ),
    );
  }
}

/// Korte bevestiging na het starten: een uitdaging die pas later begint, is nog niet "gestart" (S13).
String challengeStartedText(DateTime start) {
  final n = logicalNow();
  return start.isAfter(DateTime(n.year, n.month, n.day))
      ? tr('Challenge set for tomorrow. Good luck!', 'Uitdaging staat klaar voor morgen. Succes!')
      : tr('Challenge started. Good luck!', 'Uitdaging gestart. Succes!');
}

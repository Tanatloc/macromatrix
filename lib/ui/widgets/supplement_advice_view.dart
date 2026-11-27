import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../i18n.dart';
import '../../nutrition/supplement_advice.dart';
import '../../nutrition/insights.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import 'kit.dart';

/// Veilig gebruik: of je supplementen samen boven een veilige bovengrens komen. Niets te melden: niets getoond.
class SupplementAdvicePanel extends StatelessWidget {
  const SupplementAdvicePanel({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = context.pal;
    final advice = s.supplementAdviceList;
    if (advice.isEmpty) return const SizedBox.shrink();
    return Panel(
      shadow: false,
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.health_and_safety_rounded, size: 18, color: p.high),
              const SizedBox(width: 8),
              Expanded(child: PanelTitle(tr('Safe use', 'Veilig gebruik'), subtitle: tr('Safe upper limits', 'Veilige bovengrenzen'))),
            ],
          ),
          const SizedBox(height: 4),
          for (final a in advice) _AdviceRow(a),
        ],
      ),
    );
  }
}

class _AdviceRow extends StatefulWidget {
  const _AdviceRow(this.a);
  final SupplementAdvice a;

  @override
  State<_AdviceRow> createState() => _AdviceRowState();
}

class _AdviceRowState extends State<_AdviceRow> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final a = widget.a;
    return InkWell(
      onTap: () => setState(() => _open = !_open),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: p.line)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const StatusMark(Level.high, size: 10),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    a.title,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.ink),
                  ),
                ),
                Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 18, color: p.ink3),
              ],
            ),
            if (_open) ...[
              Padding(
                padding: const EdgeInsets.only(left: 20, top: 6),
                child: Text(a.text, style: TextStyle(fontSize: 13, height: 1.4, color: p.ink)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../nutrition/badges.dart';
import '../nutrition/levels.dart';
import '../platform/health_sync.dart';
import '../platform/home_widget_sync.dart';
import 'widgets/quick_log.dart';
import 'widgets/webgl_tip.dart';
import '../state/app_state.dart';
import '../sync/progress.dart';
import '../sync/pro.dart';

import 'screens/oracle_screen.dart';
import 'screens/planner_screen.dart';
import 'screens/shopping_screen.dart';
import 'screens/body_screen.dart';
import 'screens/diary_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/product_scan_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/supplements_screen.dart';
import 'theme.dart';
import 'widgets/add_menu.dart';
import 'widgets/tap_guard.dart';
import 'widgets/avatar.dart';
import 'widgets/badges_view.dart';
import 'widgets/celebrate.dart';
import 'widgets/share_actions.dart';
import 'widgets/kit.dart';
import 'widgets/logo.dart';
import '../i18n.dart';
import 'widgets/pro_widgets.dart';
import 'widgets/support_ask.dart';

/// Hoofdscherm met vijf tabbladen (Lichaam zit onder Profiel). Op een gsm onderaan, op een tablet als smalle rail
/// links, en op een pc als zijbalk met namen en snelkoppelingen. Op een pc opent alles binnen het tabblad, zodat de
/// zijbalk blijft staan.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _index = 0;
  late final AppState _state = context.read<AppState>();

  /// Pro (als het er is): supporterbadges kunnen een niveau stijgen als Pro begint of de maanden tellen.
  late final Pro? _pro = context.read<Pro?>();

  @override
  void initState() {
    super.initState();
    _state.addListener(_checkLevel);
    _state.addListener(_checkStreak);
    _state.addListener(_scheduleBadgeCheck);
    _pro?.addListener(_scheduleBadgeCheck);
    // Het begin van de eerste 7 dagen op dit toestel (daarvoor nooit vragen om supporter te worden)
    noteFirstUse(_state.user);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkLevel();
      // Webapp zonder WebGL (LibreWolf): een korte tip, één keer
      if (mounted) maybeShowWebGlTip(context, _state.user);
      HealthSync(_state).sync();
      HomeWidgetSync.update(_state);
      HomeWidgetSync.launchUri().then(_fromWidget);
    });
    _state.addListener(_updateWidget);
    _widgetClicks = HomeWidgetSync.clicks.listen(_fromWidget);
    _lifecycle = AppLifecycleListener(
      onPause: () => _pausedOn = _state.isToday ? dayKey(logicalNow()) : null,
      onResume: () {
        // Gisteren op Vandaag laten openstaan: na middernacht (of je dagbegin) verder op de nieuwe dag
        if (_pausedOn != null && _pausedOn != dayKey(logicalNow())) _state.goToToday();
        HealthSync(_state).sync();
      },
    );
  }

  AppLifecycleListener? _lifecycle;

  /// De dag die openstond toen de app naar de achtergrond ging, als dat vandaag was.
  String? _pausedOn;
  StreamSubscription<Uri?>? _widgetClicks;
  Timer? _widgetTimer;

  /// Widget bijwerken, hoogstens om de 2 seconden.
  void _updateWidget() {
    _widgetTimer?.cancel();
    _widgetTimer = Timer(const Duration(seconds: 2), () => HomeWidgetSync.update(_state));
  }

  /// Geopend via het widget: "Snel loggen" of gewoon Vandaag.
  void _fromWidget(Uri? uri) {
    if (uri == null || !mounted) return;
    setState(() => _index = _tab.value = 0);
    // Snel loggen hoort bij vandaag, ook als er nog een andere dag openstond
    _state.goToToday();
    if (uri.host == 'quicklog') showQuickLog(context);
  }

  @override
  void dispose() {
    _state.removeListener(_checkLevel);
    _state.removeListener(_checkStreak);
    _state.removeListener(_scheduleBadgeCheck);
    _pro?.removeListener(_scheduleBadgeCheck);
    _badgeTimer?.cancel();
    _lifecycle?.dispose();
    _state.removeListener(_updateWidget);
    _widgetClicks?.cancel();
    _widgetTimer?.cancel();
    _tab.dispose();
    _dashboardToDay.dispose();
    _dashboardToWeek.dispose();
    super.dispose();
  }

  /// Level omhoog? Dan een melding. Het laatst getoonde level staat lokaal, zodat een nieuw toestel niet alle
  /// levels van vroeger opnieuw meldt.
  static const _milestones = [7, 14, 30, 50, 100, 150, 200, 250, 300, 365, 500, 730, 1000];

  /// Mijlpaal in je reeks bereikt? Dan een feestelijke melding (één keer per mijlpaal, per toestel).
  void _checkStreak() {
    final n = _state.streak.current;
    final seen = (_state.user.setting('_streak_seen')?['n'] as int?) ?? 0;
    final hit = _milestones.where((m) => m <= n && m > seen).lastOrNull;
    if (hit == null) {
      if (n < seen) _state.user.setSetting('_streak_seen', {'n': n});
      return;
    }
    _state.user.setSetting('_streak_seen', {'n': hit});
    if (seen == 0 && n > 30 || !mounted) return;
    _celebrate(
      leading: const Icon(Icons.local_fire_department_rounded, color: Color(0xFFFF8A00), size: 28),
      text: tr('$hit days in a row! Keep that fire burning.', '$hit dagen op rij! Houd dat vuur brandend.'),
      actionLabel: tr('Share', 'Delen'),
      onAction: () => shareStreak(context, days: hit),
    ); // Na het feestje, één keer per 30 dagen: vragen om supporter te worden (support_ask.dart)
    if (hit >= supportAskStreak) {
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) maybeAskSupport(context, _state.user, streak: hit, pro: context.read<Pro?>());
      });
    }
  }

  Timer? _badgeTimer;

  /// Badges opnieuw nakijken, hoogstens om de seconde (het rekenen gaat over al je dagen).
  void _scheduleBadgeCheck() {
    _badgeTimer?.cancel();
    _badgeTimer = Timer(const Duration(seconds: 1), _checkBadges);
  }

  /// Nieuw badgeniveau verdiend? Dan een melding met "Delen". Reeks en level hebben hun eigen melding. Het laatst
  /// geziene niveau per badge staat lokaal; de eerste keer wordt alleen onthouden, zonder melding.
  void _checkBadges() {
    if (!mounted) return;
    final Map<String, int> values;
    try {
      values = context.read<Progress>().badgeValuesNow;
    } catch (_) {
      return;
    }
    final tiers = badgeTiers(values);
    final saved = _state.user.setting('_badges_seen');
    if (saved != null && tiers.entries.every((e) => (saved[e.key] as num?)?.toInt() == e.value)) return;
    _state.user.setSetting('_badges_seen', tiers);
    if (saved == null) return;
    final up = [
      for (final c in badgeCategories)
        if (c.id != 'streak' && c.id != 'level' && (tiers[c.id] ?? 0) > ((saved[c.id] as num?)?.toInt() ?? 0)) c,
    ];
    if (up.isEmpty) return;
    final c = up.first;
    final tier = tiers[c.id]!;
    _celebrate(
      leading: BadgeIcon(category: c.id, tier: tier, size: 34),
      text: tr('New badge: ${c.name} (${tierName(tier)})', 'Nieuwe badge: ${c.name} (${tierName(tier)})'),
      actionLabel: tr('Share', 'Delen'),
      onAction: () => shareBadge(context, category: c.id, tier: tier, value: values[c.id] ?? 0),
    );
  }

  /// Feestelijke melding pas na dit beeld: de actie die het level of de reeks opleverde, toont meteen daarna
  /// haar eigen melding (met Ongedaan maken). Die komt dan eerst, deze schuift erachter in de rij (N42).
  void _celebrate({required Widget leading, required String text, String? actionLabel, VoidCallback? onAction}) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showCelebration(context, leading: leading, text: text, actionLabel: actionLabel, onAction: onAction);
      });

  void _checkLevel() {
    final level = _state.level.level;
    final seen = _state.user.setting('_level_seen')?['level'] as int?;
    if (seen == level) return;
    _state.user.setSetting('_level_seen', {'level': level});
    if (seen == null || level < seen || !mounted) return;
    final stars = starsFor(level) > starsFor(seen);
    _celebrate(
      leading: LevelAvatar(avatar: _state.avatar, level: level, size: 36, frame: myFrameOf(context, listen: false)),
      text: stars
          ? tr('Level $level! You earned a new star.', 'Level $level! Je verdiende een nieuwe ster.')
          : tr('Level up: you are now level $level!', 'Level omhoog: je bent nu level $level!'),
    );
  }

  static List<(IconData, IconData, String)> get _items => [
    (Icons.wb_sunny_outlined, Icons.wb_sunny_rounded, tr('Today', 'Vandaag')),
    (Icons.dashboard_outlined, Icons.dashboard_rounded, 'Dashboard'),
    (Icons.qr_code_scanner_rounded, Icons.qr_code_scanner_rounded, 'Scan'),
    (Icons.person_outline_rounded, Icons.person_rounded, tr('Profile', 'Profiel')),
  ];

  /// Eén navigator per tabblad, zodat schermen die je opent naast de zijbalk blijven. Ze staan op elke breedte in
  /// dezelfde [_tabsKey]-boom: wordt het venster smaller of breder dan [desktopWidth], dan verandert alleen de
  /// zijbalk of de balk onderaan, en blijft een scherm dat in een tabblad openstaat gewoon staan.
  final _navigators = [for (var i = 0; i < 4; i++) GlobalKey<NavigatorState>()];
  final _tabsKey = GlobalKey();

  /// Houden bij of een tabblad een scherm open heeft, voor de terugknop (zie [_routesChanged]).
  late final _observers = [for (var i = 0; i < 4; i++) _TabObserver(_routesChanged)];

  /// Ook in een tabblad na het sluiten van een scherm heel even geen tikken (N03, zie tap_guard.dart).
  late final _guards = [for (var i = 0; i < 4; i++) tapGuard.observer()];
  bool _routesDirty = false;

  /// Een scherm geopend of gesloten in een tabblad: na dit beeld opnieuw bouwen, zodat de terugknop van het
  /// toestel eerst dat scherm sluit en pas daarna de app.
  void _routesChanged() {
    if (_routesDirty) return;
    _routesDirty = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _routesDirty = false;
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Het actieve tabblad voor de schermen in die navigators: die bouwen niet mee als de shell herbouwt.
  late final _tab = ValueNotifier(_index);

  /// Gaat af als het dagboek "Alle voedingsstoffen" opent: het dashboard toont dan die dag, niet een week of maand.
  final _dashboardToDay = ValueNotifier(0);

  /// Dashboard openen op de dag die in het dagboek gekozen is.
  void _openDayNutrients() {
    _navigators[1].currentState?.popUntil((r) => r.isFirst);
    _dashboardToDay.value++;
    _go(1);
  }

  /// Gaat af als Vandaag "Laatste 7 dagen" opent: het dashboard toont dan de week van de gekozen dag.
  final _dashboardToWeek = ValueNotifier(0);

  /// Dashboard openen op Week, als gewoon tabblad: zo blijft de menubalk staan en kom je met Vandaag terug (N16).
  void _openWeek() {
    _navigators[1].currentState?.popUntil((r) => r.isFirst);
    _dashboardToWeek.value++;
    _go(1);
  }

  void _go(int i) {
    // Een tabblad brengt je altijd naar het begin ervan (op een pc heeft elk tabblad zijn eigen navigator, en een
    // scherm dat daar nog openstond, verraste je als je via de zijbalk terugkwam). De staat van dat beginscherm
    // zelf (bv. week of maand op het dashboard) blijft bewaard.
    _navigators[i].currentState?.popUntil((r) => r.isFirst);
    // Het tabblad Vandaag brengt je ook echt naar vandaag, niet naar de dag die je laatst bekeek
    if (i == 0) context.read<AppState>().goToToday();
    // Een melding hoort bij het scherm waar ze ontstond, niet bij het volgende tabblad (N42)
    if (i != _index) ScaffoldMessenger.of(context).clearSnackBars();
    setState(() => _index = _tab.value = i);
  }

  /// De snelkoppeling waarvan het scherm nu openstaat in het tabblad Profiel: die is dan het enige gemarkeerde
  /// item in de zijbalk, niet ook nog Profiel.
  int? _shortcut;
  Route<void>? _shortcutRoute;

  /// Snelkoppeling in de zijbalk: opent het scherm in het tabblad Profiel.
  void _open(int shortcut, Widget screen) {
    final nav = _navigators[3].currentState;
    nav?.popUntil((r) => r.isFirst);
    final route = MaterialPageRoute<void>(builder: (_) => screen);
    _shortcutRoute = route;
    setState(() {
      _index = _tab.value = 3;
      _shortcut = shortcut;
    });
    nav?.push(route);
    // Terug (pijltje, Escape of Profiel in de zijbalk): weer Profiel markeren
    route.popped.then((_) {
      if (mounted && identical(_shortcutRoute, route)) setState(() => _shortcut = _shortcutRoute = null);
    });
  }

  /// De beginschermen van de vier tabbladen, met [tab] het actieve tabblad.
  List<Widget> _pagesFor(int tab) => [
    DiaryScreen(onOpenNutrients: _openDayNutrients, onOpenProfile: () => _go(3), onOpenWeek: _openWeek),
    DashboardScreen(showDay: _dashboardToDay, showWeek: _dashboardToWeek, active: tab == 1),
    const ProductScanScreen(),
    const ProfileScreen(),
  ];

  /// Tabbladicoon.
  Widget Function(int i, IconData d) _icons(BuildContext context) =>
      (i, d) => Icon(d);

  /// Het beginscherm van tabblad [i]. Op een gsm staat de balk onderaan hierin, zodat een scherm dat je in het
  /// tabblad opent er volledig overheen schuift, net als vroeger.
  Widget _tabRoot(int i) => ValueListenableBuilder(
    valueListenable: _tab,
    builder: (context, tab, _) => Scaffold(
      body: _pagesFor(tab)[i],
      bottomNavigationBar: MediaQuery.sizeOf(context).width >= _railWidth
          ? null
          // Gsm: een ronde + in het midden, met twee tabbladen links en twee rechts
          : _PhoneBar(
              items: [
                for (final j in [0, 1, 2, 3]) (j, _items[j]),
              ],
              index: tab,
              icon: _icons(context),
              onSelect: _go,
              onAdd: () {
                if (_index != 0) _go(0);
                // Binnen het tabblad Vandaag, zodat wat je opent ook blijft staan als het venster breder wordt
                showAddMenu(_navigators[0].currentContext ?? this.context);
              },
            ),
    ),
  );

  /// De grote titel van Vandaag, maar als aanpassing van de gewone titelstijl: knoppen animeren hun thema, en dat
  /// lukt niet tussen een stijl die erft en een die dat niet doet (bij het smaller of breder maken van het venster).
  static TextStyle? _bigTitle(ThemeData theme) {
    final h = theme.textTheme.headlineMedium;
    return theme.appBarTheme.titleTextStyle?.copyWith(
      fontSize: h?.fontSize,
      fontWeight: h?.fontWeight,
      letterSpacing: h?.letterSpacing,
      height: h?.height,
      color: h?.color,
    );
  }

  Size? _lastSize;

  /// Meer in de rail: de snelkoppelingen van de zijbalk in een lijst.
  void _showMore(List<(IconData, String, VoidCallback)> shortcuts) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    // Zo hoog als nodig: alle zeven passen ook in een laag venster
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 480),
    builder: (sheet) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          for (final (i, l, go) in shortcuts)
            ListTile(
              leading: Icon(i),
              title: Text(l),
              onTap: () {
                Navigator.of(sheet).pop();
                go();
              },
            ),
        ],
      ),
    ),
  );

  /// Vanaf deze breedte (tot [desktopWidth]) een smalle rail links in plaats van de balk onderaan.
  static const _railWidth = 800.0;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final theme = Theme.of(context);
    final icon = _icons(context);
    final size = MediaQuery.sizeOf(context);
    final width = size.width;
    final desktop = width >= desktopWidth;
    // Venster verkleind of vergroot: een uitlegballon (bv. de reeks) bleef anders op de oude plek hangen (N81)
    if (_lastSize != null && _lastSize != size) WidgetsBinding.instance.addPostFrameCallback((_) => Tooltip.dismissAllToolTips());
    _lastSize = size;
    // De schermen die op een pc in de zijbalk onder SNEL NAAR staan; in de rail onder Meer
    final shortcuts = <(IconData, String, VoidCallback)>[
      (Icons.event_note_outlined, tr('Meal planner', 'Maaltijdplanner'), () => _open(0, const PlannerScreen())),
      (Icons.shopping_cart_outlined, tr('Shopping list', 'Boodschappenlijst'), () => _open(1, const ShoppingScreen())),
      (Icons.travel_explore_rounded, tr('Oracle', 'Orakel'), () => _open(2, const OracleScreen())),
      (Icons.monitor_weight_outlined, tr('Body', 'Lichaam'), () => _open(3, const BodyScreen())),
      (Icons.medication_outlined, tr('Supplements', 'Supplementen'), () => _open(4, const SupplementsScreen())),
      (Icons.settings_outlined, tr('Settings', 'Instellingen'), () => _open(5, const SettingsScreen())),
    ];

    // De tabbladen met hun navigators. Door [_tabsKey] verhuist deze boom mee als de indeling verandert, in plaats
    // van opnieuw gemaakt te worden.
    final tabs = PopScope(
      key: _tabsKey,
      // Terugknop van het toestel: eerst het scherm sluiten dat in het tabblad openstaat
      canPop: !(_navigators[_index].currentState?.canPop() ?? false),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _navigators[_index].currentState?.maybePop();
      },
      // Schermen met een titelbalk (snelkoppelingen, details) krijgen op een pc dezelfde grote titel als Vandaag
      // en Profiel, zodat de kop niet per scherm verspringt
      child: Theme(
        data: desktop
            ? theme.copyWith(appBarTheme: theme.appBarTheme.copyWith(titleTextStyle: _bigTitle(theme), toolbarHeight: 76, titleSpacing: 8))
            : theme,
        child: IndexedStack(
          index: _index,
          children: [
            for (var i = 0; i < _navigators.length; i++)
              // Een tabblad dat niet zichtbaar is, mag geen sneltoetsen of focus pakken
              TickerMode(
                enabled: i == _index,
                child: Navigator(
                  key: _navigators[i],
                  observers: [_observers[i], _guards[i]],
                  onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => _tabRoot(i)),
                ),
              ),
          ],
        ),
      ),
    );

    // Meldingen op een pc of met de rail: zwevend boven de inhoud, niet over de zijbalk heen, en hoogstens 560 px
    // breed (S15)
    Widget besideSide(double side, Widget child) {
      final content = width - side;
      final w = math.min(560.0, content - 32);
      final inset = theme.snackBarTheme.insetPadding ?? EdgeInsets.zero;
      return Theme(
        data: theme.copyWith(
          snackBarTheme: theme.snackBarTheme.copyWith(
            insetPadding: EdgeInsets.fromLTRB(side + (content - w) / 2, inset.top, (content - w) / 2, inset.bottom),
          ),
        ),
        child: child,
      );
    }

    if (desktop) {
      return besideSide(
        _sideBarWidth,
        Scaffold(
          body: Row(
            children: [
              _SideBar(
                items: _items,
                index: _index == 3 && _shortcut != null ? -1 : _index,
                shortcut: _index == 3 ? _shortcut : null,
                icon: icon,
                onSelect: _go,
                shortcuts: shortcuts,
              ),
              Expanded(child: tabs),
            ],
          ),
        ),
      );
    }

    if (width >= _railWidth) {
      return besideSide(
        81,
        Scaffold(
          body: Row(
            children: [
              NavigationRail(
                // Een scherm uit Meer staat open: dan is Meer gemarkeerd, niet Profiel
                selectedIndex: _index == 3 && _shortcut != null ? _items.length : _index,
                onDestinationSelected: (i) => i < _items.length ? _go(i) : _showMore(shortcuts),
                labelType: NavigationRailLabelType.all,
                destinations: [
                  for (final (i, (o, s, l)) in _items.indexed) NavigationRailDestination(icon: icon(i, o), selectedIcon: icon(i, s), label: Text(l)),
                  // De rail heeft geen plaats voor alle snelkoppelingen van de zijbalk (N81)
                  NavigationRailDestination(icon: const Icon(Icons.more_horiz_rounded), label: Text(tr('More', 'Meer'))),
                ],
              ),
              VerticalDivider(width: 1, color: p.line),
              Expanded(child: tabs),
            ],
          ),
        ),
      );
    }
    // Gsm: de balk onderaan zit in het beginscherm van elk tabblad (zie [_tabRoot]). Geen Scaffold eromheen, zodat
    // meldingen onderaan boven die balk verschijnen en niet erover.
    return tabs;
  }
}

/// Meldt elke wijziging in de schermen van een tabblad.
class _TabObserver extends NavigatorObserver {
  _TabObserver(this.onChange);
  final VoidCallback onChange;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    // Een nieuw scherm: meldingen van het vorige (bv. "Meting verwijderd") volgen niet mee (N42). Vensters en
    // menu's laten ze staan.
    if (route is PageRoute && previousRoute != null) {
      final c = navigator?.context;
      if (c != null) ScaffoldMessenger.maybeOf(c)?.clearSnackBars();
    }
    onChange();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => onChange();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => onChange();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => onChange();
}

/// Breedte van de zijbalk op een pc.
const _sideBarWidth = 236.0;

/// Navigatie onderaan op een gsm: twee tabbladen, de +-knop, twee tabbladen.
class _PhoneBar extends StatelessWidget {
  const _PhoneBar({required this.items, required this.index, required this.icon, required this.onSelect, required this.onAdd});
  final List<(int, (IconData, IconData, String))> items;
  final int index;
  final Widget Function(int i, IconData d) icon;
  final void Function(int) onSelect;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget tab((int, (IconData, IconData, String)) item) {
      final (i, (o, sel, label)) = item;
      final on = i == index;
      return Expanded(
        child: Semantics(
          selected: on,
          button: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Material(
              // Actief: een licht vlak met bovenaan een koraal streepje, zoals de tabbalk van PulseMatrix
              color: on ? p.ink.withValues(alpha: dark ? 0.06 : 0.05) : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => onSelect(i),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (on)
                      Positioned(
                        top: 3,
                        child: Container(
                          width: 14,
                          height: 2,
                          decoration: BoxDecoration(
                            color: p.brand,
                            borderRadius: BorderRadius.circular(2),
                            boxShadow: [BoxShadow(color: p.brand.withValues(alpha: 0.8), blurRadius: 10)],
                          ),
                        ),
                      ),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconTheme(
                          data: IconThemeData(size: 22, color: on ? p.ink : p.ink3),
                          child: icon(i, on ? sel : o),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          label.toUpperCase(),
                          // Voorlezen in gewone letters, niet als afkorting
                          semanticsLabel: label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: kMono,
                            fontSize: 8.5,
                            letterSpacing: 1,
                            fontWeight: FontWeight.w500,
                            color: on ? p.ink : p.ink3,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Een zwevende balk met afgeronde hoeken en een haarlijnrand die bovenaan oplicht (zoals PulseMatrix)
    final frame = dark ? const [Color(0x29FFFFFF), Color(0x0AFFFFFF)] : const [Color(0x1F000000), Color(0x12000000)];
    return Padding(
      // De grootste van beide marges: [SafeArea] alleen las 0 als Android de navigatiebalk even niet doorgaf, en dan
      // zat deze balk eronder
      padding: EdgeInsets.fromLTRB(12, 4, 12, 10 + math.max(MediaQuery.viewPaddingOf(context).bottom, MediaQuery.paddingOf(context).bottom)),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: frame),
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.95 : 0.16),
              blurRadius: 48,
              offset: const Offset(0, 24),
              spreadRadius: -12,
            ),
          ],
        ),
        child: Container(
          margin: const EdgeInsets.all(1),
          padding: const EdgeInsets.all(5),
          height: 66,
          decoration: BoxDecoration(color: dark ? const Color(0xFF0E0F12) : p.surface, borderRadius: BorderRadius.circular(21)),
          child: Row(
            children: [
              tab(items[0]),
              tab(items[1]),
              Expanded(
                child: Center(child: AddButton(onPressed: onAdd)),
              ),
              tab(items[2]),
              tab(items[3]),
            ],
          ),
        ),
      ),
    );
  }
}

/// Zijbalk op een pc: logo, de vier tabbladen met hun naam, snelkoppelingen, en onderaan je level en reeks.
class _SideBar extends StatelessWidget {
  const _SideBar({
    required this.items,
    required this.index,
    required this.shortcut,
    required this.icon,
    required this.onSelect,
    required this.shortcuts,
  });

  final List<(IconData, IconData, String)> items;

  /// Het gemarkeerde tabblad (-1: geen, want een snelkoppeling staat open).
  final int index;

  /// De snelkoppeling die openstaat, of null.
  final int? shortcut;
  final Widget Function(int i, IconData d) icon;
  final void Function(int) onSelect;
  final List<(IconData, String, VoidCallback)> shortcuts;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = context.watch<AppState>();
    final level = s.level.level;
    final streak = s.streak.current;
    // Laag venster (bv. een laptop met de browserbalken): alles iets compacter
    final low = MediaQuery.sizeOf(context).height < 760;
    return Container(
      width: _sideBarWidth,
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(right: BorderSide(color: p.line)),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(20, low ? 14 : 22, 16, low ? 14 : 22),
              child: Row(
                children: [
                  const MatrixLogo(size: 34),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'MacroMatrix',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.ink, letterSpacing: -0.3),
                    ),
                  ),
                ],
              ),
            ),
            // In een laag venster scrollen de tabbladen en snelkoppelingen, zodat je level onderaan heel blijft
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, (o, sel, label)) in items.indexed)
                      _SideItem(icon: icon(i, i == index ? sel : o), label: label, selected: i == index, onTap: () => onSelect(i)),
                    Padding(padding: EdgeInsets.fromLTRB(22, low ? 14 : 22, 16, 8), child: Eyebrow(tr('Shortcuts', 'Snel naar'))),
                    for (final (j, (ic, label, onTap)) in shortcuts.indexed)
                      _SideItem(icon: Icon(ic), label: label, selected: j == shortcut, onTap: onTap, small: true),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(low ? 8 : 12),
              child: Material(
                color: p.surface2,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => onSelect(3),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        LevelAvatar(avatar: s.avatar, level: level, size: 38, frame: myFrameOf(context)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Level $level',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.ink),
                              ),
                              Text(
                                streak > 0
                                    ? (streak == 1 ? tr('1 day in a row', '1 dag op rij') : tr('$streak days in a row', '$streak dagen op rij'))
                                    : tr('Log today to start a streak', 'Log vandaag voor een reeks'),
                                style: TextStyle(fontSize: 12, color: p.ink2),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        if (streak > 0) Icon(Icons.local_fire_department_rounded, color: p.brand, size: 20),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({required this.icon, required this.label, required this.selected, required this.onTap, this.small = false});
  final Widget icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1.5),
      child: Material(
        color: selected ? p.ink.withValues(alpha: 0.06) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: SizedBox(
            height: small ? 38 : 44,
            child: Row(
              children: [
                // Actief: een koraal streepje links, zoals het streepje in de tabbalk van PulseMatrix
                Container(
                  width: 2,
                  height: 16,
                  decoration: BoxDecoration(
                    color: selected ? p.brand : Colors.transparent,
                    borderRadius: BorderRadius.circular(2),
                    boxShadow: selected ? [BoxShadow(color: p.brand.withValues(alpha: 0.7), blurRadius: 8)] : null,
                  ),
                ),
                const SizedBox(width: 10),
                IconTheme(
                  data: IconThemeData(size: small ? 20 : 22, color: selected ? p.ink : p.ink2),
                  child: icon,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: small ? 13.5 : 14.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? p.ink : p.ink2,
                    ),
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

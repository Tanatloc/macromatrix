/// Je badges, titels en showcase: alles berekend uit je eigen dagboek, op dit toestel.
///
/// Supporterbadges en -titels tellen alleen met Pro (zie supporter.dart); zonder [pro] telt alles als geen Pro.
library;

import 'package:flutter/foundation.dart';

import '../nutrition/badges.dart';
import '../nutrition/supporter.dart';
import '../state/app_state.dart';
import 'account.dart';
import 'pro.dart';
import 'supporter_tracker.dart';

class Progress extends ChangeNotifier {
  Progress(this.state, this.account, {this.pro}) {
    state.addListener(_changed);
    account.addListener(_changed);
    pro?.addListener(_changed);
    _supporter = pro == null ? null : SupporterTracker(state.user, account, pro!);
    _supporter?.update();
  }

  final AppState state;
  final Account account;
  final Pro? pro;
  SupporterTracker? _supporter;

  void _changed() {
    _supporter?.update();
    notifyListeners();
  }

  /// Loopt Pro nu?
  bool get proActive => pro?.isPro ?? false;

  /// Je Pro-geschiedenis (eerste Pro-datum, maanden, wat je verdiende).
  SupporterRecord get supporterRecord => supporterRecordOf(state.user);

  /// Supportertitels: Supporter zodra je Pro hebt of had, Stichter als dat in het eerste jaar was.
  bool get hadPro => proActive || supporterRecord.hadPro;
  bool get founder => isFounder(supporterRecord.firstPro ?? (proActive ? DateTime.now() : null));

  /// Titels die je nu mag kiezen.
  List<ProfileTitle> get availableTitlesNow => availableTitles(tiers, supporter: hadPro, founder: founder);

  /// Je waarde en niveau per badgecategorie, met de supporterbadges (alleen met Pro; zie supporter.dart).
  Map<String, int> get badgeValuesNow => {
    ...badgeValues(days: state.dayStats, level: state.level, scanned: state.scannedCount),
    ...supporterValues(
      active: proActive,
      record: supporterRecord,
      now: DateTime.now(),
      customFoods: proActive ? state.user.customFoodCount() : 0,
      offShared: proActive ? offSharedCount(state.user) : 0,
      recipes: proActive ? state.user.recipeCount() : 0,
    ),
  };
  Map<String, int> get tiers => badgeTiers(badgeValuesNow);

  /// De badges op je profiel en deelkaarten: je eigen keuze (ook als die kleiner is dan 3), anders je hoogste 3 (S08).
  List<String> get showcase => showcaseOf(state.showcase, tiers, fill: !state.showcaseChosen);

  @override
  void dispose() {
    state.removeListener(_changed);
    account.removeListener(_changed);
    pro?.removeListener(_changed);
    super.dispose();
  }
}

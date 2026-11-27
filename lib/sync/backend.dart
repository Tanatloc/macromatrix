/// Waar je gegevens staan: alleen op dit toestel, op je eigen server (server/selfhost), of in de MacroMatrix-cloud.
///
/// De keuze staat in de lokale instelling `_storage` (gaat nooit naar een server). Alles wat een dienst van
/// macromatrix.eu nodig heeft (AI, Supporter, Open Food Facts via de cloud, de updatecontrole, de roadmap) bestaat
/// alleen in de cloud: zie [Backend.cloud]. Wie lokaal werkt of zelf host, ziet die functies niet en de app neemt
/// dan nooit contact op met macromatrix.eu.
library;

import 'package:flutter/foundation.dart';

import '../data/user_db.dart';

enum Storage {
  /// Alleen op dit toestel, zonder account.
  device,

  /// Op je eigen server (Docker, zie de README).
  selfHosted,

  /// MacroMatrix-cloud (api.macromatrix.eu).
  cloud,
}

class Backend {
  Backend._();

  /// Adres van de MacroMatrix-cloud (dart-define API_URL). Leeg in builds zonder cloud.
  static const cloudUrl = String.fromEnvironment('API_URL');

  /// De webapp uit de Docker-container (dart-define SELF_HOSTED=true): de server is het adres waar de app vandaan
  /// komt, en de cloud bestaat in die build niet.
  static const selfHostedWeb = bool.fromEnvironment('SELF_HOSTED');

  static const _key = '_storage';

  /// Kan je de cloud kiezen? Alleen in een build met API_URL (tests zetten [debugCloudAvailable]).
  static bool get cloudAvailable => !selfHostedWeb && (cloudUrl.isNotEmpty || debugCloudAvailable);

  @visibleForTesting
  static bool debugCloudAvailable = false;

  /// Seintje als de keuze verandert (voor schermen en diensten die erop wachten).
  static final changes = ValueNotifier<int>(0);

  static Storage? _storage;
  static String _selfUrl = '';
  static bool _off = false;

  /// De gekozen opslag, of null als er nog niets gekozen is (welkomscherm).
  static Storage? get storage => selfHostedWeb ? Storage.selfHosted : _storage;

  /// Adres van je eigen server (zonder / op het einde), of leeg.
  static String get selfUrl => selfHostedWeb ? Uri.base.origin : _selfUrl;

  /// Het adres van de server waarmee de app praat: je eigen server of de cloud.
  static String get url => storage == Storage.selfHosted ? selfUrl : cloudUrl;

  /// De diensten van macromatrix.eu (AI, Supporter, updatecontrole, roadmap, merkproducten): alleen in de cloud.
  static bool get cloud => !selfHostedWeb && _storage == Storage.cloud;

  /// Zelf gehost (met een adres).
  static bool get selfHosted => storage == Storage.selfHosted && selfUrl.isNotEmpty;

  /// Merkproducten opzoeken bij Open Food Facts (en de Amerikaanse merkendatabank): alleen in de cloud, en alleen
  /// als je het zelf aanzette. Je zoekterm of barcode gaat dan naar die diensten.
  static bool get onlineProducts => cloud && _off;

  /// De keuze lezen bij het opstarten. Oudere installaties hebben nog geen keuze: ingelogd (in de cloud) wordt
  /// cloud, bewust zonder account wordt dit toestel.
  static void load(UserDb db) {
    final s = db.setting(_key);
    final mode = s?['mode'] as String?;
    _selfUrl = (s?['url'] as String?) ?? '';
    _off = s?['off'] == true;
    _storage = switch (mode) {
      'device' => Storage.device,
      'self' => Storage.selfHosted,
      'cloud' => Storage.cloud,
      _ => null,
    };
    if (_storage == null) {
      final session = db.setting('_cf_session')?['token'] ?? db.setting('_session')?['json'];
      if (session is String && session.isNotEmpty) {
        _storage = Storage.cloud;
        // Wie de app al gebruikte, kende merkproducten via Open Food Facts: blijft zo tot je het uitzet
        _off = true;
      } else if (db.setting('_local_only')?['on'] == true) {
        _storage = Storage.device;
      }
      if (_storage != null) _save(db);
    }
    changes.value++;
  }

  /// Kiezen waar je gegevens staan. [url]: het adres van je eigen server.
  static void choose(UserDb db, Storage? storage, {String? url}) {
    _storage = storage;
    if (url != null) _selfUrl = normalizeUrl(url);
    _save(db);
    changes.value++;
  }

  /// Open Food Facts aan of uit (alleen in de cloud).
  static void setOnlineProducts(UserDb db, bool on) {
    _off = on;
    _save(db);
    changes.value++;
  }

  static void _save(UserDb db) => db.setSetting(_key, {
    'mode': switch (_storage) {
      Storage.device => 'device',
      Storage.selfHosted => 'self',
      Storage.cloud => 'cloud',
      null => null,
    },
    'url': _selfUrl,
    'off': _off,
  });

  /// "mm.thuis.lan:8790" -> "http://mm.thuis.lan:8790"; zonder schuine streep op het einde.
  static String normalizeUrl(String raw) {
    var u = raw.trim();
    if (u.isEmpty) return '';
    if (!u.contains('://')) u = 'http://$u';
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u;
  }

  /// Voor tests: alles terug naar niet gekozen.
  @visibleForTesting
  static void debugReset({Storage? storage, String url = '', bool off = false}) {
    _storage = storage;
    _selfUrl = url;
    _off = off;
    changes.value++;
  }
}

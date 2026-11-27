// Waar je gegevens staan (lib/sync/backend.dart): de keuze, de overgang van oudere installaties, en dat de app
// buiten de cloud nooit online producten opzoekt.
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:macromatrix/data/fdc_client.dart';
import 'package:macromatrix/data/food_db.dart';
import 'package:macromatrix/data/off_client.dart';
import 'package:macromatrix/data/user_db.dart';
import 'package:macromatrix/state/app_state.dart';
import 'package:macromatrix/sync/backend.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late UserDb db;
  setUp(() => db = UserDb(sqlite3.openInMemory()));
  tearDown(() => Backend.debugReset(storage: Storage.cloud, off: true));

  group('keuze', () {
    test('nieuwe installatie: nog niets gekozen, dus geen cloud en geen merkproducten online', () {
      Backend.load(db);
      expect(Backend.storage, isNull);
      expect(Backend.cloud, isFalse);
      expect(Backend.onlineProducts, isFalse);
    });

    test('ingelogd in een oudere versie: blijft cloud, met Open Food Facts aan zoals het was', () {
      db.setSetting('_cf_session', {'token': 'abc'});
      Backend.load(db);
      expect(Backend.storage, Storage.cloud);
      expect(Backend.cloud, isTrue);
      expect(Backend.onlineProducts, isTrue);
      expect(db.setting('_storage')?['mode'], 'cloud');
    });

    test('bewust zonder account in een oudere versie: dit toestel', () {
      db.setSetting('_local_only', {'on': true});
      Backend.load(db);
      expect(Backend.storage, Storage.device);
      expect(Backend.cloud, isFalse);
    });

    test('eigen server: adres netjes, geen cloud, en de keuze blijft bewaard (lokaal, nooit gesynchroniseerd)', () {
      Backend.choose(db, Storage.selfHosted, url: ' mm.thuis.lan:8790/ ');
      expect(Backend.selfUrl, 'http://mm.thuis.lan:8790');
      expect(Backend.url, 'http://mm.thuis.lan:8790');
      expect(Backend.selfHosted, isTrue);
      expect(Backend.cloud, isFalse);
      expect(UserDb.isLocalSetting('_storage'), isTrue);
      Backend.debugReset();
      Backend.load(db);
      expect(Backend.storage, Storage.selfHosted);
      expect(Backend.selfUrl, 'http://mm.thuis.lan:8790');
    });

    test('merkproducten online: alleen in de cloud, en alleen als je het aanzet', () {
      Backend.choose(db, Storage.cloud);
      Backend.setOnlineProducts(db, false);
      expect(Backend.onlineProducts, isFalse);
      Backend.setOnlineProducts(db, true);
      expect(Backend.onlineProducts, isTrue);
      Backend.choose(db, Storage.selfHosted, url: 'https://mm.example.org');
      expect(Backend.onlineProducts, isFalse);
    });
  });

  group('geen verkeer naar buiten zonder merkproducten online', () {
    late List<Uri> calls;
    late AppState state;
    setUp(() {
      calls = [];
      final net = MockClient((r) async {
        calls.add(r.url);
        return http.Response('{}', 404);
      });
      state = AppState(
        foods: FoodDb(sqlite3.open('assets/db/foods.db', mode: OpenMode.readOnly)),
        user: db,
        off: OffClient(client: net),
        fdc: FdcClient(client: net),
      );
    });

    for (final storage in [Storage.device, Storage.selfHosted, Storage.cloud]) {
      test('${storage.name}: barcode opzoeken en productcheck blijven op het toestel', () async {
        Backend.debugReset(storage: storage, url: 'https://mm.example.org');
        expect(await state.lookupBarcode('5400000000001'), isNull);
        expect(await state.productInfo('5400000000001'), isNull);
        expect(calls, isEmpty);
      });
    }

    test('cloud met merkproducten online aan: dan wel', () async {
      Backend.debugReset(storage: Storage.cloud, off: true);
      await state.lookupBarcode('5400000000001');
      expect(calls, isNotEmpty);
    });
  });
}

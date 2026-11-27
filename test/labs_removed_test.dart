// Bloedwaarden zijn uit de app (27-11): wat een oudere versie bewaarde, blijft niet ongezien op het toestel liggen.
import 'package:flutter_test/flutter_test.dart';
import 'package:macromatrix/data/user_db.dart';
import 'package:sqlite3/sqlite3.dart';

bool hasLabs(Database db) => db.select("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'labs'").isNotEmpty;

void main() {
  test('nieuwe installatie: geen tabel voor bloedwaarden', () {
    final db = sqlite3.openInMemory();
    UserDb(db);
    expect(hasLabs(db), isFalse);
  });

  test('bijgewerkt van een versie met bloedwaarden: de tabel en haar inhoud zijn weg', () {
    final db = sqlite3.openInMemory();
    UserDb(db);
    db.execute('''
      CREATE TABLE labs (id TEXT PRIMARY KEY, day TEXT NOT NULL, name TEXT NOT NULL, value REAL NOT NULL);
      INSERT INTO labs VALUES ('x', '2026-09-01', 'Ferritin', 85);
      PRAGMA user_version = 7;
    ''');
    UserDb(db);
    expect(hasLabs(db), isFalse);
    expect(UserDb.backupTables, isNot(contains('labs')));
  });
}

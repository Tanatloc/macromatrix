// D1 op een gewoon SQLite-bestand (node:sqlite), voor de zelf gehoste server: dezelfde vorm als de D1-binding van
// Cloudflare (prepare/bind/first/all/run/raw, batch als één transactie). Migraties uit ../migrations worden bij het
// starten uitgevoerd en bijgehouden in d1_migrations, zoals wrangler dat doet.
import { readFileSync, readdirSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';

const MIGRATIONS = new URL('../migrations/', import.meta.url);

class Statement {
  constructor(db, sql, params = []) {
    this.db = db;
    this.sql = sql;
    this.params = params;
  }
  bind(...params) {
    return new Statement(this.db, this.sql, params.map((p) => (p === undefined ? null : typeof p === 'boolean' ? (p ? 1 : 0) : p)));
  }
  _run(mode) {
    try {
      const st = this.db.prepare(this.sql);
      // Zoals D1: een opdracht zonder resultaatrijen (INSERT/UPDATE/DELETE zonder RETURNING) geeft changes terug
      const noRows = !/\breturning\b/i.test(this.sql) && !/^\s*(select|pragma|with)\b/i.test(this.sql);
      if ((mode === 'run' || mode === 'auto') && noRows) {
        const r = st.run(...this.params);
        return { results: [], success: true, meta: { changes: Number(r.changes), last_row_id: Number(r.lastInsertRowid) } };
      }
      const rows = st.all(...this.params).map((r) => ({ ...r }));
      return { results: rows, success: true, meta: { changes: rows.length } };
    } catch (e) {
      throw new Error(`D1_ERROR: ${e.message}: SQLITE_ERROR`);
    }
  }
  async all() {
    return this._run('all');
  }
  async run() {
    return this._run('run');
  }
  async first(col) {
    const r = this._run('all').results[0] ?? null;
    return col === undefined ? r : (r?.[col] ?? null);
  }
  async raw() {
    return this._run('all').results.map((r) => Object.values(r));
  }
}

/** Openen (of aanmaken) en de migraties uitvoeren die er nog niet op staan. Geeft de binding en de ruwe databank. */
export function openD1(file) {
  const db = new DatabaseSync(file);
  db.exec('PRAGMA journal_mode = WAL');
  db.exec('PRAGMA busy_timeout = 5000');
  db.exec('PRAGMA foreign_keys = ON');
  migrate(db);
  return {
    raw: db,
    binding: {
      prepare: (sql) => new Statement(db, sql),
      async batch(stmts) {
        db.exec('BEGIN');
        try {
          const out = stmts.map((s) => s._run('auto'));
          db.exec('COMMIT');
          return out;
        } catch (e) {
          db.exec('ROLLBACK');
          throw e;
        }
      },
      async exec(sql) {
        db.exec(sql);
        return { count: 1 };
      },
    },
  };
}

export function migrate(db) {
  db.exec(`CREATE TABLE IF NOT EXISTS d1_migrations (
    id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT UNIQUE, applied_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)`);
  const done = new Set(db.prepare('SELECT name FROM d1_migrations').all().map((r) => r.name));
  const files = readdirSync(MIGRATIONS).filter((f) => f.endsWith('.sql')).sort();
  for (const f of files) {
    if (done.has(f)) continue;
    db.exec('BEGIN');
    try {
      db.exec(readFileSync(new URL(f, MIGRATIONS), 'utf8'));
      db.prepare('INSERT INTO d1_migrations (name) VALUES (?)').run(f);
      db.exec('COMMIT');
      console.log(`migratie ${f}`);
    } catch (e) {
      db.exec('ROLLBACK');
      throw new Error(`migratie ${f} mislukt: ${e.message}`);
    }
  }
}

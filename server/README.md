# MacroMatrix server

The sync server: a Cloudflare Worker (`macromatrix-api`) with D1 for the MacroMatrix cloud, and the same code as a
plain Node process for self-hosting (`selfhost/`, see "Host it yourself" in the main README).

- `src/`: the Worker (Better Auth accounts, sync, live notifications, and the cloud-only extras: AI, Supporter).
- `migrations/`: database schema (SQLite), applied by wrangler on D1 and by `selfhost/d1.mjs` at start.
- `selfhost/`: `run.mjs` (Node 22.15+ server with SQLite, WebSockets, the web app and nightly backups), `d1.mjs` (D1 on
  `node:sqlite`) and `admin.mjs` (list users, reset a password, delete a user). Self-hosted, `SELF_HOSTED=1`: no email,
  accounts are confirmed at once, and `MM_SIGNUP=closed` closes sign-ups.
- `tool/d1_check.mjs`: checks the sync triggers on a real D1.
- `test/`: `npm test` (node:sqlite, Node 22.5 or newer).

```sh
npm ci --ignore-scripts
npx wrangler d1 migrations apply DB --env staging --local
MM_WEB=../build/web node selfhost/run.mjs     # self-hosted, on http://localhost:8790
```

## Backups and recovery

- **Every night (02:30 UTC)** the Worker writes the whole database, gzipped and encrypted with AES-256-GCM
  (`BACKUP_KEY`), to R2: `daily/YYYY-MM-DD.mmb` plus a manifest (`.json`: row count and hash per table). R2 deletes
  them after 30 days (the privacy policy promises that). Sessions, codes and rate limits are not included.
- **Every month (1st, 04:00 UTC)** the latest backup is restored into a separate D1 (`RESTORE_DB`) and compared
  with its manifest; the result goes to `checks/` and a failure mails `ADMIN_EMAIL`.
- **Weekly** a machine outside Cloudflare copies the backups with rclone (read-only R2 key for that bucket).
- **Quick undo** of a mistake in the last 30 days: D1 Time Travel,
  `wrangler d1 time-travel restore DB --env <env> --timestamp <ISO time>` (or `--bookmark`).
- **Full recovery from a backup file**, also without Cloudflare:
  `node tool/backup_restore.mjs <file.mmb> --key-file <file with BACKUP_KEY=…> --sql restore.sql`
  restores into a local SQLite database, checks it against the manifest, and writes SQL for a new D1:
  `wrangler d1 migrations apply <db> --remote` then `wrangler d1 execute <db> --remote --file restore.sql`.
- Without `BACKUP_KEY` a backup cannot be read: keep a copy of the key outside Cloudflare.

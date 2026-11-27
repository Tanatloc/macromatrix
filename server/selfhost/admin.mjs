// Beheer van een zelf gehoste server, voor wat anders een mail nodig heeft:
//
//   node selfhost/admin.mjs users                     alle accounts
//   node selfhost/admin.mjs reset-password <e-mail>   nieuw tijdelijk wachtwoord (overal uitgelogd)
//   node selfhost/admin.mjs delete-user <e-mail>      account en al zijn gegevens weg
//
// In Docker: docker compose exec macromatrix node selfhost/admin.mjs users
import { randomBytes } from 'node:crypto';
import { join, resolve } from 'node:path';
import { hashPassword } from 'better-auth/crypto';
import { openD1 } from './d1.mjs';

const [cmd, email] = process.argv.slice(2);
const { raw: db } = openD1(join(resolve(process.env.MM_DATA || './data'), 'macromatrix.db'));

function userByEmail(e) {
  const u = e && db.prepare('SELECT id, email FROM "user" WHERE lower(email) = lower(?)').get(e.trim());
  if (!u) {
    console.error(`Geen account met ${e ?? '(leeg)'}.`);
    process.exit(1);
  }
  return u;
}

if (cmd === 'users') {
  const rows = db.prepare('SELECT email, "createdAt" AS created FROM "user" ORDER BY "createdAt"').all();
  if (!rows.length) console.log('Nog geen accounts.');
  for (const r of rows) console.log(`${r.email}\t${String(r.created).slice(0, 10)}`);
} else if (cmd === 'reset-password') {
  const u = userByEmail(email);
  // Letters en cijfers, zodat het aan de wachtwoordregel voldoet
  const password = `${randomBytes(9).toString('base64url').replace(/[-_]/g, 'x')}7a`;
  db.prepare(`UPDATE account SET password = ?, "updatedAt" = ? WHERE "userId" = ? AND "providerId" = 'credential'`).run(
    await hashPassword(password),
    new Date().toISOString(),
    u.id,
  );
  db.prepare('DELETE FROM session WHERE "userId" = ?').run(u.id);
  console.log(`Nieuw wachtwoord voor ${u.email}: ${password}`);
  console.log('Log daarmee in en kies in de app een eigen wachtwoord (Instellingen > Account).');
} else if (cmd === 'delete-user') {
  const u = userByEmail(email);
  db.prepare('DELETE FROM "user" WHERE id = ?').run(u.id);
  console.log(`Account ${u.email} en al zijn gegevens zijn verwijderd.`);
} else {
  console.log('Gebruik: node selfhost/admin.mjs users | reset-password <e-mail> | delete-user <e-mail>');
  process.exit(cmd ? 1 : 0);
}

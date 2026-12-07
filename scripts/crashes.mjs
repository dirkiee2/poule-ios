// Haalt de crashrapporten van TestFlight op (alleen als een tester "Deel met ontwikkelaar" koos) en toont
// alleen het technische deel: soort fout en de regels van de app in de vastgelopen draad.
// Deze repository is openbaar: nooit namen, e-mailadressen, opmerkingen of toestelnamen tonen.
// Gebruik: node scripts/crashes.mjs <bundle-id> <pad naar .p8>
import crypto from 'node:crypto';
import fs from 'node:fs';
import { technisch } from './crashtekst.mjs';

const [bundle, keyPath] = process.argv.slice(2);
const { ASC_KEY_ID: kid, ASC_ISSUER_ID: iss } = process.env;
if (!bundle || !keyPath || !kid || !iss) { console.log('Geen sleutel of bundle-id: overgeslagen.'); process.exit(0); }

const b64 = x => Buffer.from(typeof x === 'string' ? x : JSON.stringify(x)).toString('base64url');
const now = Math.floor(Date.now() / 1000);
const head = b64({ alg: 'ES256', kid, typ: 'JWT' }), body = b64({ iss, iat: now, exp: now + 1200, aud: 'appstoreconnect-v1' });
const sig = crypto.sign('sha256', Buffer.from(`${head}.${body}`), { key: fs.readFileSync(keyPath, 'utf8'), dsaEncoding: 'ieee-p1363' }).toString('base64url');
const jwt = `${head}.${body}.${sig}`;
const api = async pad => {
  const r = await fetch('https://api.appstoreconnect.apple.com' + pad, { headers: { authorization: 'Bearer ' + jwt } });
  const j = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(`${pad.split('?')[0]}: ${r.status} ${JSON.stringify(j.errors?.map(e => e.detail || e.title) || j)}`);
  return j;
};

const apps = await api(`/v1/apps?filter[bundleId]=${encodeURIComponent(bundle)}&limit=5`);
const app = apps.data.find(d => d.attributes.bundleId === bundle);
if (!app) { console.log('App niet gevonden bij App Store Connect.'); process.exit(0); }
const subs = await api(`/v1/apps/${app.id}/betaFeedbackCrashSubmissions?limit=20&sort=-createdDate&fields[betaFeedbackCrashSubmissions]=createdDate,deviceModel,osVersion,appPlatform,buildBundleId,architecture,connectionType,batteryPercentage,timeZone`).catch(e => ({ fout: e.message }));
if (subs.fout) { console.log('Crashrapporten ophalen lukte niet:', subs.fout); process.exit(0); }
console.log(`${subs.data.length} gedeelde crashrapport(en) gevonden (nieuwste eerst).`);
for (const s of subs.data) {
  const a = s.attributes || {};
  console.log(`\n=== ${a.createdDate} · ${a.deviceModel || '?'} · iOS ${a.osVersion || '?'} ===`);
  const log = await api(`/v1/betaFeedbackCrashSubmissions/${s.id}/crashLog`).catch(e => ({ fout: e.message }));
  if (log.fout) { console.log('  rapport niet beschikbaar:', log.fout); continue; }
  for (const r of technisch(log.data?.attributes?.logText)) console.log(r);
}

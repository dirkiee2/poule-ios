// Zet bij Apple de mogelijkheid "Push Notifications" aan voor de app (App ID), zodat het profiel dat Xcode bij
// het uploaden maakt pushmeldingen toestaat. Gebruikt de App Store Connect API-sleutel uit de GitHub-geheimen.
// Doet niets als het al aan staat. Gebruik: node scripts/push-capability.mjs <bundle-id> <pad naar .p8>
import crypto from 'node:crypto';
import fs from 'node:fs';

const [bundle, keyPath] = process.argv.slice(2);
const { ASC_KEY_ID: kid, ASC_ISSUER_ID: iss } = process.env;
if (!bundle || !keyPath || !kid || !iss) { console.log('Geen sleutel of bundle-id: overgeslagen.'); process.exit(0); }

const b64 = x => Buffer.from(typeof x === 'string' ? x : JSON.stringify(x)).toString('base64url');
const now = Math.floor(Date.now() / 1000);
const head = b64({ alg: 'ES256', kid, typ: 'JWT' }), body = b64({ iss, iat: now, exp: now + 600, aud: 'appstoreconnect-v1' });
const sig = crypto.sign('sha256', Buffer.from(`${head}.${body}`), { key: fs.readFileSync(keyPath, 'utf8'), dsaEncoding: 'ieee-p1363' }).toString('base64url');
const jwt = `${head}.${body}.${sig}`;
const api = async (pad, opt = {}) => {
  const r = await fetch('https://api.appstoreconnect.apple.com' + pad, { ...opt, headers: { authorization: 'Bearer ' + jwt, 'content-type': 'application/json' } });
  const j = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(`${pad}: ${r.status} ${JSON.stringify(j.errors?.map(e => e.detail || e.title) || j)}`);
  return j;
};

const ids = await api(`/v1/bundleIds?filter[identifier]=${encodeURIComponent(bundle)}&limit=20`);
const app = ids.data.find(d => d.attributes.identifier === bundle);
if (!app) { console.log(`App ID ${bundle} niet gevonden bij Apple; Xcode maakt hem bij het uploaden.`); process.exit(0); }
const caps = await api(`/v1/bundleIds/${app.id}/bundleIdCapabilities`);
if (caps.data.some(c => c.attributes.capabilityType === 'PUSH_NOTIFICATIONS')) { console.log('Push Notifications staat al aan.'); process.exit(0); }
await api('/v1/bundleIdCapabilities', { method: 'POST', body: JSON.stringify({ data: { type: 'bundleIdCapabilities',
  attributes: { capabilityType: 'PUSH_NOTIFICATIONS' }, relationships: { bundleId: { data: { type: 'bundleIds', id: app.id } } } } }) });
console.log('Push Notifications aangezet voor ' + bundle + '.');

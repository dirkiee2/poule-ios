// Zet bij Apple mogelijkheden (capabilities) aan voor de app (App ID), zodat het profiel dat Xcode bij het
// uploaden maakt ze toestaat. Gebruikt de App Store Connect API-sleutel uit de GitHub-geheimen.
// Doet niets als ze al aan staan. Gebruik: node scripts/push-capability.mjs <bundle-id> <pad naar .p8> [SOORT ...]
// Standaard PUSH_NOTIFICATIONS; bijvoorbeeld ook APPLE_ID_AUTH (inloggen met Apple).
import crypto from 'node:crypto';
import fs from 'node:fs';

const [bundle, keyPath, ...gevraagd] = process.argv.slice(2);
const soorten = gevraagd.length ? gevraagd : ['PUSH_NOTIFICATIONS'];
// Soorten met extra instellingen (Apple eist die bij inloggen met Apple).
const INSTELLINGEN = { APPLE_ID_AUTH: [{ key: 'APPLE_ID_AUTH_APP_CONSENT', options: [{ key: 'PRIMARY_APP_CONSENT' }] }] };
export const aanvraag = (soort, id) => ({ data: { type: 'bundleIdCapabilities',
  attributes: { capabilityType: soort, ...(INSTELLINGEN[soort] ? { settings: INSTELLINGEN[soort] } : {}) },
  relationships: { bundleId: { data: { type: 'bundleIds', id } } } } });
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
for (const soort of soorten) {
  if (caps.data.some(c => c.attributes.capabilityType === soort)) { console.log(`${soort} staat al aan.`); continue; }
  await api('/v1/bundleIdCapabilities', { method: 'POST', body: JSON.stringify(aanvraag(soort, app.id)) });
  console.log(`${soort} aangezet voor ${bundle}.`);
}

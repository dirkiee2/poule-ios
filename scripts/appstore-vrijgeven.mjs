// Zet een door Apple goedgekeurde versie openbaar in de App Store ("Release this version").
// Alleen gebruiken als Dirk daar uitdrukkelijk om vraagt. Werkt alleen bij de toestand "Pending Developer Release".
// De uitvoer is openbaar: nooit namen, contactgegevens, App-ID's of webadressen tonen.
// Gebruik: node scripts/appstore-vrijgeven.mjs <bundle-id> <pad naar .p8> <versie> <build>
import crypto from 'node:crypto';
import fs from 'node:fs';

const [bundle, keyPath, versie, build] = process.argv.slice(2);
const { ASC_KEY_ID: kid, ASC_ISSUER_ID: iss } = process.env;
if (!/^\d+\.\d+(\.\d+)?$/.test(versie || '') || !/^\d+$/.test(build || '') || !kid || !iss) { console.log('Versie, build of sleutel ontbreekt.'); process.exit(1); }

const b64 = x => Buffer.from(JSON.stringify(x)).toString('base64url');
const now = Math.floor(Date.now() / 1000);
const kop = `${b64({ alg: 'ES256', kid, typ: 'JWT' })}.${b64({ iss, iat: now, exp: now + 900, aud: 'appstoreconnect-v1' })}`;
const sig = crypto.sign('sha256', Buffer.from(kop), { key: fs.readFileSync(keyPath, 'utf8'), dsaEncoding: 'ieee-p1363' }).toString('base64url');
const api = async (method, pad, data) => {
  const r = await fetch('https://api.appstoreconnect.apple.com' + pad, {
    method, headers: { authorization: `Bearer ${kop}.${sig}`, 'content-type': 'application/json' },
    body: data ? JSON.stringify({ data }) : undefined,
  });
  const j = r.status === 204 ? {} : await r.json().catch(() => ({}));
  if (!r.ok) {
    console.log(`${method} mislukt: ${r.status}`);
    for (const e of j.errors || []) console.log(`  ${e.code}: ${e.title} ${String(e.detail || '').replace(/\d{6,}|[0-9a-f-]{30,}|\S+@\S+|https?:\S+/g, '…')}`);
    process.exit(1);
  }
  return j;
};
const staatVan = v => v.attributes.appVersionState || v.attributes.appStoreState;

const app = (await api('GET', `/v1/apps?filter[bundleId]=${encodeURIComponent(bundle)}&limit=5`)).data.find(d => d.attributes.bundleId === bundle);
if (!app) { console.log('App niet gevonden.'); process.exit(1); }
const v = (await api('GET', `/v1/apps/${app.id}/appStoreVersions?filter[versionString]=${versie}&filter[platform]=IOS&limit=1`)).data[0];
if (!v) { console.log(`Versie ${versie} niet gevonden.`); process.exit(1); }
if (staatVan(v) !== 'PENDING_DEVELOPER_RELEASE') { console.log(`Versie ${versie} wacht niet op vrijgave (${staatVan(v)}): niets gedaan.`); process.exit(1); }
const b = (await api('GET', `/v1/appStoreVersions/${v.id}/build?fields[builds]=version`)).data;
if (b?.attributes?.version !== build) { console.log(`Bij versie ${versie} hoort een andere build dan ${build}: niets gedaan.`); process.exit(1); }

await api('POST', '/v1/appStoreVersionReleaseRequests', {
  type: 'appStoreVersionReleaseRequests',
  relationships: { appStoreVersion: { data: { type: 'appStoreVersions', id: v.id } } },
});
console.log(`Vrijgave van ${versie} (${build}) is aangevraagd.`);
let staat = '';
for (let i = 0; i < 20; i++) {
  staat = staatVan((await api('GET', `/v1/appStoreVersions/${v.id}`)).data);
  if (staat === 'READY_FOR_DISTRIBUTION') break;
  await new Promise(r => setTimeout(r, 15000));
}
console.log(`Toestand nu: ${staat}`);

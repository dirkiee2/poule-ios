// Zet een nieuwe versie als CONCEPT klaar in App Store Connect: versie, build, "wat is er nieuw", handmatig vrijgeven.
// Dient niets in, geeft niets vrij en wijzigt alleen de gevraagde versie zolang die nog een concept is.
// De uitvoer is openbaar: nooit namen, contactgegevens, App-ID's of webadressen tonen.
// Gebruik: node scripts/appstore-concept.mjs <bundle-id> <pad naar .p8> <versie> <build>
import crypto from 'node:crypto';
import fs from 'node:fs';

const [bundle, keyPath, versie, build] = process.argv.slice(2);
const { ASC_KEY_ID: kid, ASC_ISSUER_ID: iss } = process.env;
if (!/^\d+\.\d+(\.\d+)?$/.test(versie || '') || !/^\d+$/.test(build || '') || !kid || !iss) { console.log('Versie, build of sleutel ontbreekt.'); process.exit(1); }
const nieuw = fs.readFileSync(new URL(`../appstore/nieuw-${versie}.txt`, import.meta.url), 'utf8').trim();

const b64 = x => Buffer.from(JSON.stringify(x)).toString('base64url');
const now = Math.floor(Date.now() / 1000);
const kop = `${b64({ alg: 'ES256', kid, typ: 'JWT' })}.${b64({ iss, iat: now, exp: now + 600, aud: 'appstoreconnect-v1' })}`;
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

const app = (await api('GET', `/v1/apps?filter[bundleId]=${encodeURIComponent(bundle)}&limit=5`)).data.find(d => d.attributes.bundleId === bundle);
if (!app) { console.log('App niet gevonden.'); process.exit(1); }
const b = (await api('GET', `/v1/builds?filter[app]=${app.id}&filter[version]=${build}&filter[preReleaseVersion.version]=${versie}&limit=1`)).data[0];
if (!b || b.attributes.processingState !== 'VALID' || b.attributes.expired) { console.log(`Build ${versie} (${build}) is niet bruikbaar.`); process.exit(1); }

let v = (await api('GET', `/v1/apps/${app.id}/appStoreVersions?filter[versionString]=${versie}&filter[platform]=IOS&limit=1`)).data[0];
if (!v) {
  v = (await api('POST', '/v1/appStoreVersions', {
    type: 'appStoreVersions', attributes: { platform: 'IOS', versionString: versie, releaseType: 'MANUAL' },
    relationships: { app: { data: { type: 'apps', id: app.id } } },
  })).data;
  console.log(`Concept ${versie} aangemaakt.`);
}
const staat = v.attributes.appVersionState || v.attributes.appStoreState;
if (staat !== 'PREPARE_FOR_SUBMISSION') { console.log(`Versie ${versie} is geen concept (${staat}): niets gewijzigd.`); process.exit(1); }
await api('PATCH', `/v1/appStoreVersions/${v.id}`, { type: 'appStoreVersions', id: v.id, attributes: { releaseType: 'MANUAL' } });
await api('PATCH', `/v1/appStoreVersions/${v.id}/relationships/build`, { type: 'builds', id: b.id });
for (const l of (await api('GET', `/v1/appStoreVersions/${v.id}/appStoreVersionLocalizations?limit=20`)).data) {
  await api('PATCH', `/v1/appStoreVersionLocalizations/${l.id}`, { type: 'appStoreVersionLocalizations', id: l.id, attributes: { whatsNew: nieuw } });
}
console.log(`Klaar: ${versie} staat als concept klaar met build ${build}. Er is niets ingediend.`);

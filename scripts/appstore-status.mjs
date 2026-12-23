// Leest bij App Store Connect hoe de app ervoor staat: versies, builds en wat er nog leeg is. Verandert niets.
// Deze repository (en dus ook de uitvoer) is openbaar: nooit namen, telefoonnummers, e-mail, webadressen,
// App-ID's of teksten tonen, alleen "ingevuld" of "leeg", aantallen en toestanden.
// Gebruik: node scripts/appstore-status.mjs <bundle-id> <pad naar .p8>
import crypto from 'node:crypto';
import fs from 'node:fs';

const [bundle, keyPath] = process.argv.slice(2);
const { ASC_KEY_ID: kid, ASC_ISSUER_ID: iss } = process.env;
if (!bundle || !keyPath || !kid || !iss) { console.log('Geen sleutel of bundle-id.'); process.exit(1); }

const b64 = x => Buffer.from(JSON.stringify(x)).toString('base64url');
const now = Math.floor(Date.now() / 1000);
const kop = `${b64({ alg: 'ES256', kid, typ: 'JWT' })}.${b64({ iss, iat: now, exp: now + 600, aud: 'appstoreconnect-v1' })}`;
const sig = crypto.sign('sha256', Buffer.from(kop), { key: fs.readFileSync(keyPath, 'utf8'), dsaEncoding: 'ieee-p1363' }).toString('base64url');
// alleen GET; een fout toont de status en de foutcode, niet de hele tekst
const lees = async pad => {
  const r = await fetch('https://api.appstoreconnect.apple.com' + pad, { headers: { authorization: `Bearer ${kop}.${sig}` } });
  const j = await r.json().catch(() => ({}));
  if (!r.ok) return { fout: `${r.status} ${(j.errors || []).map(e => e.code).join(', ')}` };
  return j;
};
const vol = x => (x === null || x === undefined || x === '' ? 'LEEG' : 'ingevuld');

const apps = await lees(`/v1/apps?filter[bundleId]=${encodeURIComponent(bundle)}&limit=5`);
if (apps.fout) { console.log('App opvragen lukte niet:', apps.fout); process.exit(1); }
const app = apps.data.find(d => d.attributes.bundleId === bundle);
if (!app) { console.log('App niet gevonden.'); process.exit(1); }
console.log(`Hoofdtaal: ${app.attributes.primaryLocale} · inhoud van derden: ${vol(app.attributes.contentRightsDeclaration)}`);

console.log('\nVersies');
const vs = await lees(`/v1/apps/${app.id}/appStoreVersions?limit=10`);
if (vs.fout) console.log('  lukte niet:', vs.fout);
for (const v of vs.data || []) {
  const a = v.attributes;
  const b = await lees(`/v1/appStoreVersions/${v.id}/build?fields[builds]=version`);
  console.log(`  ${a.versionString} (${a.platform}): ${a.appVersionState || a.appStoreState} · vrijgeven: ${a.releaseType} · build ${b.data?.attributes?.version || b.fout || 'geen'} · copyright ${vol(a.copyright)}`);
  const ls = await lees(`/v1/appStoreVersions/${v.id}/appStoreVersionLocalizations?limit=20`);
  for (const l of ls.data || []) {
    const t = l.attributes;
    console.log(`    ${t.locale}: beschrijving ${vol(t.description)}, trefwoorden ${vol(t.keywords)}, ondersteuning ${vol(t.supportUrl)}, promotietekst ${vol(t.promotionalText)}, wat is er nieuw ${vol(t.whatsNew)}`);
    const sets = await lees(`/v1/appStoreVersionLocalizations/${l.id}/appScreenshotSets?include=appScreenshots&limit=20`);
    for (const s of sets.data || []) console.log(`      schermafbeeldingen ${s.attributes.screenshotDisplayType}: ${s.relationships?.appScreenshots?.data?.length ?? '?'}`);
  }
  const rd = await lees(`/v1/appStoreVersions/${v.id}/appStoreReviewDetail`);
  if (rd.data) console.log(`    voor de keurder: contact ${vol(rd.data.attributes.contactEmail)}, notities ${vol(rd.data.attributes.notes)}, inloggen verplicht: ${rd.data.attributes.demoAccountRequired}`);
}

console.log('\nLaatste builds');
const bs = await lees(`/v1/builds?filter[app]=${app.id}&sort=-uploadedDate&limit=6&include=preReleaseVersion`);
if (bs.fout) console.log('  lukte niet:', bs.fout);
for (const b of bs.data || []) {
  const pv = (bs.included || []).find(i => i.type === 'preReleaseVersions' && i.id === b.relationships?.preReleaseVersion?.data?.id);
  console.log(`  ${pv?.attributes?.version || '?'} (${b.attributes.version}): ${b.attributes.processingState} · verlopen: ${b.attributes.expired} · versleuteling: ${b.attributes.usesNonExemptEncryption}`);
}

console.log('\nIndieningen');
const rs = await lees(`/v1/reviewSubmissions?filter[app]=${app.id}&limit=10`);
if (rs.fout) console.log('  lukte niet:', rs.fout);
for (const r of rs.data || []) console.log(`  ${r.attributes.platform}: ${r.attributes.state} · ${(r.attributes.submittedDate || '').slice(0, 10)}`);

const av = await lees(`/v1/apps/${app.id}/appAvailabilityV2?include=territoryAvailabilities&limit[territoryAvailabilities]=50`);
if (av.fout) console.log('\nLanden: lukte niet:', av.fout);
else {
  const t = await lees(`/v2/appAvailabilities/${av.data.id}/territoryAvailabilities?limit=200&include=territory`);
  const aan = (t.data || []).filter(x => x.attributes.available);
  console.log(`\nLanden aan: ${aan.length}${aan.length <= 5 ? ' (' + aan.map(x => x.relationships?.territory?.data?.id).join(', ') + ')' : ''} · nieuwe landen vanzelf: ${av.data.attributes.availableInNewTerritories}`);
}

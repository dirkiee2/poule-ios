// Alleen de technische regels uit een crashrapport van iOS (oud tekstformaat of nieuw .ips/JSON).
export function technisch(tekst) {
  const uit = [];
  const t = String(tekst || '');
  for (const re of [/^Exception Type:.*$/m, /^Exception Codes:.*$/m, /^Termination Reason:.*$/m, /^Crashed Thread:.*$/m, /^Application Specific Information:[\s\S]*?\n\n/m]) {
    const m = t.match(re); if (m) uit.push(m[0].trim().slice(0, 400));
  }
  // vastgelopen draad: "Thread 0 Crashed:" t/m de lege regel
  const draad = t.match(/^Thread \d+ Crashed:[^\n]*\n([\s\S]*?)\n\s*\n/m);
  if (draad) uit.push('Vastgelopen draad:', ...draad[1].split('\n').slice(0, 40).map(r => '  ' + r.replace(/\s+/g, ' ').trim()));
  // JSON-vorm (.ips): tweede deel is JSON met exception en threads
  if (!draad) {
    const i = t.indexOf('\n{');
    try {
      const j = JSON.parse(i >= 0 ? t.slice(i + 1) : t);
      if (j.exception) uit.push('Fout: ' + JSON.stringify(j.exception));
      if (j.asi) uit.push('Uitleg: ' + JSON.stringify(j.asi).slice(0, 600));
      const imgs = j.usedImages || [];
      const th = (j.threads || []).find(x => x.triggered);
      if (th) uit.push('Vastgelopen draad:', ...(th.frames || []).slice(0, 40).map(f => `  ${imgs[f.imageIndex]?.name || '?'}  ${f.symbol || ''}${f.sourceFile ? ` (${f.sourceFile}:${f.sourceLine})` : ''} +${f.imageOffset}`));
    } catch { /* geen JSON */ }
  }
  return uit.length ? uit : ['(geen technische regels gevonden in het rapport)'];
}


// node scripts/crashtekst.mjs <bestanden...>: druk ze af (gebruikt door de bouwstraat na de rondgang)
if (import.meta.url === `file://${process.argv[1]}`) {
  const fs = await import('node:fs');
  for (const f of process.argv.slice(2)) {
    console.log(`\n=== Crashrapport ${f.split('/').pop()} ===`);
    for (const r of technisch(fs.readFileSync(f, 'utf8'))) console.log(r);
  }
}

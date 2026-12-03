// Puntentelling voor de meldingen. Dit is een letterlijke kopie van calc(), roundPoints(), medalWinners()
// en ranking() uit public/app.js, maar met de gegevens als parameters in plaats van uit de app-staat.
// Pas je de puntentelling in app.js aan, pas hem dan ook hier aan.

export function parseScore(s) { const m = /^\s*(\d{1,2})\s*-\s*(\d{1,2})\s*$/.exec(s || ''); return m ? [+m[1], +m[2]] : null; }
export function norm(s) { return String(s || '').normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/\s+/g, ' ').trim().toLowerCase(); }
export function sameName(a, b) { const x = norm(a), y = norm(b); return !!x && x === y; }
// eigen doelpunt: één vaste keuze; telt voor de ploeg die het doelpunt krijgt, wie het ook maakte
export const ED = 'Eigen doelpunt';
export function isEd(n) { return /^\s*(eigen\s*(doelpunt|goal)|e\.?\s*d\.?|own\s*goal)\s*$/i.test(String(n || '')); }
export function sameScorer(a, b) { return sameName(a, b) || (isEd(a) && isEd(b)); }
export function eqScorer(a, b) { return norm(a) === norm(b) || (isEd(a) && isEd(b)); }   // ook leeg = leeg
export function scPred(p, m) { if (!p) return { h: '', a: '' }; if (p.sc) return { h: p.sc[m.id]?.h || '', a: p.sc[m.id]?.a || '' }; return { h: p.sh || '', a: p.sa || '' }; }
const pad2 = n => String(n).padStart(2, '0');

export function calc(m, p) {
  const r = parseScore(m.result); if (!r) return null;
  const w = m.type === 'WvdD';
  const ps = p && p.scores ? parseScore(p.scores[m.id]) : null;
  let base = 0;
  if (ps) {
    const sg = x => Math.sign(x[0] - x[1]);
    if (ps[0] === r[0] && ps[1] === r[1]) base = w ? 12 : 10;
    else if (sg(ps) === sg(r)) {
      if (sg(r) === 0) base = w ? 8 : 7;
      else if (ps[0] === r[0] || ps[1] === r[1]) base = w ? 8 : 7;
      else base = w ? 6 : 5;
    } else if (ps[0] === r[0]) base = 2;
    else if (ps[1] === r[1]) base = 2;
  }
  let hitH = false, hitA = false;
  // scoorde een ploeg niet, dan telt "geen doelpuntenmaker voorspeld" als goed (alleen met een voorspelde uitslag); zelfde regel als in de app
  if (w && p) { const sp = scPred(p, m), none = x => !String(x || '').trim(); hitH = r[0] > 0 ? sameScorer(sp.h, m.scorerHome) : !!ps && none(sp.h); hitA = r[1] > 0 ? sameScorer(sp.a, m.scorerAway) : !!ps && none(sp.a); }
  return { pts: base + (hitH ? 4 : 0) + (hitA ? 4 : 0), base };
}

// D = { rounds: {r01:{round, matches}}, preds: {"08_Dirk": {...}}, extras, final, players: [...], kickoff: m => ms }
export function makeScoring(D) {
  const roundNums = () => Object.values(D.rounds).map(r => r.round).sort((a, b) => a - b);
  const matchesOf = r => (D.rounds['r' + pad2(r)]?.matches || []);
  const pred = (r, p) => D.preds[pad2(r) + '_' + p];
  const roundHasResult = r => matchesOf(r).some(m => parseScore(m.result));
  const roundPoints = (r, p) => { let t = 0; for (const m of matchesOf(r)) { const c = calc(m, pred(r, p)); if (c) t += c.pts; } return t; };
  const medalWinners = (r, now) => {
    // zoals isLocked in de app: begonnen, of gestaakt (op slot vanaf de oorspronkelijke aftrap)
    const ms = matchesOf(r); if (!ms.length || !roundHasResult(r) || !ms.every(m => ((D.kickoff(m) <= now || (m.status === 'gestaakt' && m.lockAt && m.lockAt <= now)) && parseScore(m.result)) || (m.status && !parseScore(m.result)))) return [];   // pas als alle uitslagen er zijn; inhaalwedstrijd houdt de rondewinnaar niet tegen
    const pts = D.players.map(p => [p, roundPoints(r, p)]); const mx = Math.max(...pts.map(x => x[1]));
    return mx > 0 ? pts.filter(x => x[1] === mx).map(x => x[0]) : [];
  };
  const extraPoints = p => {
    const f = D.final; if (!f) return null;
    const e = D.extras[p] || {}; const st = e.standing || []; let t = 0, any = false;
    (f.standing || []).forEach((team, i) => {
      if (!team) return; any = true;
      const q = st.indexOf(team); if (q < 0) return;
      const d = Math.abs(q - i);
      if (d === 0) t += i === 0 ? 30 : 10; else if (d === 1) t += 6; else if (d === 2) t += 2;
    });
    if (f.topscorer) { any = true; if (sameName(e.topscorer, f.topscorer)) t += 30; }
    return any ? t : null;
  };
  const ranking = (upto, withExtras, now) => {
    const rows = D.players.map(p => {
      let pts = 0, medals = 0;
      for (const r of roundNums()) { if (r > upto) continue; pts += roundPoints(r, p); if (medalWinners(r, now).includes(p)) medals++; }
      const ex = withExtras ? extraPoints(p) : null;
      return { p, pts: pts + (ex || 0), ex, medals };
    });
    rows.sort((a, b) => b.pts - a.pts || b.medals - a.medals || a.p.localeCompare(b.p));
    let rank = 0; rows.forEach((x, i) => { if (i === 0 || x.pts !== rows[i - 1].pts || x.medals !== rows[i - 1].medals) rank = i + 1; x.rank = rank; });
    return rows;
  };
  return { roundNums, matchesOf, pred, roundPoints, medalWinners, ranking };
}

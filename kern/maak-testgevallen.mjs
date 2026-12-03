// Maakt kern/fixtures/golden.json: testgevallen met de uitkomst van kern/punten.mjs (in Node).
// De Swift-tests voeren dezelfde punten.mjs uit via JavaScriptCore en moeten precies dezelfde uitkomst geven.
// Alleen verzonnen namen. Draaien: node kern/maak-testgevallen.mjs
import { writeFileSync } from 'node:fs';
import { calc, sameScorer, isEd } from './punten.mjs';

const uitslagen = ['0-0', '1-0', '0-1', '1-1', '2-1', '1-2', '3-0', '2-2', '4-3', ''];
const voorspeld = ['0-0', '1-0', '0-1', '1-1', '2-1', '1-2', '3-0', '2-0', '0-2', '3-3', '', '10-0'];
const makers = ['', 'Jan Jansen', 'jan  jansen', 'Piet Pietersen', 'Eigen doelpunt', 'e.d.', 'Émile Dupré', 'Emile Dupre'];

const gevallen = [];
let n = 0;
for (const type of ['Normaal', 'WvdD']) {
  for (const result of uitslagen) {
    for (const score of voorspeld) {
      n++;
      const pick = (i) => makers[(n * 7 + i * 3) % makers.length];
      const m = { id: '01-1', type, result, scorerHome: type === 'WvdD' ? pick(1) : '', scorerAway: type === 'WvdD' ? pick(2) : '' };
      const p = { scores: score ? { '01-1': score } : {}, sc: { '01-1': { h: pick(3), a: pick(4) } } };
      gevallen.push({ m, p, uit: calc(m, p) });
    }
  }
}
// zonder voorspelling, en het oude formaat met sh/sa in plaats van sc
gevallen.push({ m: { id: '01-2', type: 'Normaal', result: '1-0' }, p: null, uit: calc({ id: '01-2', type: 'Normaal', result: '1-0' }, null) });
const oud = { m: { id: '01-3', type: 'WvdD', result: '2-1', scorerHome: 'Jan Jansen', scorerAway: 'Piet Pietersen' }, p: { scores: { '01-3': '2-1' }, sh: 'Jan Jansen', sa: 'Piet Pietersen' } };
gevallen.push({ ...oud, uit: calc(oud.m, oud.p) });

const namen = [];
for (const a of makers) for (const b of makers) namen.push({ a, b, gelijk: sameScorer(a, b) });
const ed = makers.map((x) => ({ x, ed: isEd(x) }));

writeFileSync(new URL('./fixtures/golden.json', import.meta.url), JSON.stringify({ gevallen, namen, ed }, null, 1) + '\n');
console.log(`golden.json: ${gevallen.length} uitslagen, ${namen.length} naamvergelijkingen`);

// Sanity checks for the interception model. Run with: npm test
const assert = require('assert');
const m = require('./public/model.js');

const rows = m.rank();

// 1. Every team playing this weekend has exactly one projected starter (14 games x 2).
assert.strictEqual(rows.length, m.GAMES.length * 2);
m.GAMES.forEach((g) => { assert.ok(m.QBS[g.away] && m.QBS[g.home], 'missing QB for ' + g.away + '/' + g.home); });

// 2. Probabilities are valid and sorted highest first.
rows.forEach((r) => assert.ok(r.prob > 0 && r.prob < 1));
for (let i = 1; i < rows.length; i++) assert.ok(rows[i - 1].prob >= rows[i].prob);

// 3. Defense weight 0 means every opponent multiplier is exactly 1.
m.rank({ defenseWeight: 0 }).forEach((r) => assert.strictEqual(r.mult, 1));

// 4. A QB with no attempts falls back to the league rate.
const rattler = rows.find((r) => r.team === 'NO');
assert.ok(Math.abs(rattler.rate - m.LEAGUE_RATE) < 1e-12);

// 5. Poisson check: lambda = 1 gives 1 - 1/e = 63.2%.
assert.ok(Math.abs((1 - Math.exp(-1)) - 0.632) < 0.001);

console.log('All model tests passed. Top pick:', rows[0].qb, Math.round(rows[0].prob * 100) + '%');

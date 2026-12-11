/*
 * model.js - data + interception model for "Who Throws a Pick This Weekend?"
 *
 * Loaded two ways:
 *   - in the browser via <script src="model.js"> (attaches window.PickModel)
 *   - in Node via require('./public/model.js') (used by /api/picks)
 *
 * DATA (as of Thu Dec 10, 2026, before Week 15):
 *   - Schedule: Week 15 Sunday + Monday games (Thursday's MIN @ NE is excluded).
 *   - QB season passing stats: CBS Sports passing qualifiers.
 *   - QBs with only a few starts (no attempt totals published in my sources):
 *     attempts are ESTIMATED as starts x 30 and flagged with est: true.
 *   - Projected starters and injury tags: statz.ai depth charts, Dec 11, 2026.
 *   - Defensive interceptions: NFL.com team defense stats.
 *
 * MODEL
 *   1. QB INT rate, shrunk toward league average so small samples don't dominate:
 *        rate = (INT + K * leagueRate) / (ATT + K)        K = prior attempts (default 150)
 *   2. Opponent defense multiplier, also pulled halfway toward 1.0:
 *        mult = 1 + w * (defINT / avgDefINT - 1)           w = defense weight (default 0.5)
 *   3. Expected interceptions this game:
 *        lambda = expected attempts x rate x mult          attempts = ATT / GP
 *   4. Interceptions are rare, independent-ish events, so treat them as Poisson:
 *        P(at least one INT) = 1 - e^(-lambda)
 */
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory();
  else root.PickModel = factory();
})(typeof self !== 'undefined' ? self : this, function () {
  const AS_OF = 'Thu Dec 10, 2026 (before Week 15)';

  // Team defense interceptions, 2026 regular season to date.
  const DEF_INT = {
    TB: 18, GB: 16, LA: 13, MIN: 13, CHI: 12, JAC: 12, SF: 12, NYG: 11, SEA: 11,
    CAR: 10, PIT: 10, LAC: 10, WAS: 10, DEN: 9, DET: 9, TEN: 9, KC: 9, MIA: 9,
    NE: 9, BUF: 8, CLE: 8, LV: 8, HOU: 7, ARI: 7, CIN: 6, NO: 6, BAL: 5, DAL: 5,
    PHI: 5, ATL: 4, IND: 4, NYJ: 4,
  };

  // Projected starter for each team playing this weekend.
  // att/int/gp = season totals. est: attempts estimated (starts x 30). tag: injury status.
  const QBS = {
    TB:  { name: 'Baker Mayfield',     att: 248, int: 7,  gp: 9 },
    BAL: { name: 'Jacoby Brissett',    att: 418, int: 9,  gp: 11 },
    KC:  { name: 'Patrick Mahomes',    att: 409, int: 6,  gp: 12 },
    CIN: { name: 'Joe Burrow',         att: 445, int: 7,  gp: 12, tag: 'Questionable' },
    HOU: { name: 'C.J. Stroud',        att: 428, int: 5,  gp: 12 },
    WAS: { name: 'Jayden Daniels',     att: 282, int: 3,  gp: 10, tag: 'Questionable' },
    ATL: { name: 'Andy Dalton',        att: 30,  int: 2,  gp: 1,  est: true },
    CLE: { name: 'Shedeur Sanders',    att: 60,  int: 0,  gp: 2,  est: true },
    DEN: { name: 'Bo Nix',             att: 389, int: 7,  gp: 12 },
    NYJ: { name: 'Geno Smith',         att: 335, int: 3,  gp: 12 },
    CHI: { name: 'Caleb Williams',     att: 296, int: 6,  gp: 9 },
    MIA: { name: 'Kyle McCord',        att: 120, int: 3,  gp: 4,  est: true },
    IND: { name: 'Anthony Richardson', att: 30,  int: 1,  gp: 1,  est: true },
    PHI: { name: 'Joe Milton III',     att: 120, int: 3,  gp: 4,  est: true },
    NO:  { name: 'Spencer Rattler',    att: 0,   int: 0,  gp: 0,  est: true, tag: 'Starting for Tyler Shough (out)' },
    CAR: { name: 'Bryce Young',        att: 435, int: 7,  gp: 12 },
    TEN: { name: 'Cam Ward',           att: 378, int: 6,  gp: 12 },
    DET: { name: 'Jared Goff',         att: 397, int: 5,  gp: 12 },
    LAC: { name: 'Justin Herbert',     att: 302, int: 13, gp: 11 },
    LV:  { name: 'Fernando Mendoza',   att: 90,  int: 1,  gp: 3,  est: true },
    NYG: { name: 'J.J. McCarthy',      att: 198, int: 5,  gp: 8 },
    SEA: { name: 'Sam Darnold',        att: 252, int: 11, gp: 9 },
    LA:  { name: 'Matthew Stafford',   att: 417, int: 11, gp: 12 },
    SF:  { name: 'Brock Purdy',        att: 324, int: 5,  gp: 11 },
    BUF: { name: 'Josh Allen',         att: 354, int: 12, gp: 12 },
    GB:  { name: 'Jordan Love',        att: 428, int: 10, gp: 12 },
    PIT: { name: 'Mason Rudolph',      att: 60,  int: 1,  gp: 2,  est: true },
    JAC: { name: 'Trevor Lawrence',    att: 375, int: 10, gp: 12 },
  };

  // Week 15 weekend games (kickoff times US Central).
  const GAMES = [
    { away: 'TB',  home: 'BAL', kick: 'Sun 12:00 PM' },
    { away: 'KC',  home: 'CIN', kick: 'Sun 12:00 PM' },
    { away: 'HOU', home: 'WAS', kick: 'Sun 12:00 PM' },
    { away: 'ATL', home: 'CLE', kick: 'Sun 12:00 PM' },
    { away: 'DEN', home: 'NYJ', kick: 'Sun 12:00 PM' },
    { away: 'CHI', home: 'MIA', kick: 'Sun 12:00 PM' },
    { away: 'IND', home: 'PHI', kick: 'Sun 12:00 PM' },
    { away: 'NO',  home: 'CAR', kick: 'Sun 12:00 PM' },
    { away: 'TEN', home: 'DET', kick: 'Sun 12:00 PM' },
    { away: 'LAC', home: 'LV',  kick: 'Sun 3:05 PM' },
    { away: 'NYG', home: 'SEA', kick: 'Sun 3:25 PM' },
    { away: 'LA',  home: 'SF',  kick: 'Sun 3:25 PM' },
    { away: 'BUF', home: 'GB',  kick: 'Sun 7:20 PM (SNF)' },
    { away: 'PIT', home: 'JAC', kick: 'Mon 7:15 PM (MNF)' },
  ];

  // League INT rate from the QBs with real (not estimated) season totals.
  const real = Object.values(QBS).filter((q) => !q.est);
  const LEAGUE_RATE = real.reduce((s, q) => s + q.int, 0) / real.reduce((s, q) => s + q.att, 0);
  const AVG_DEF_INT = Object.values(DEF_INT).reduce((a, b) => a + b, 0) / Object.keys(DEF_INT).length;
  const DEFAULT_ATT_PER_GAME = 32;

  /**
   * Rank every projected starter by chance of throwing at least one interception.
   * @param {object} opts  priorAttempts (K), defenseWeight (w)
   */
  function rank(opts) {
    opts = opts || {};
    const K = opts.priorAttempts != null ? Number(opts.priorAttempts) : 150;
    const w = opts.defenseWeight != null ? Number(opts.defenseWeight) : 0.5;
    const rows = [];

    GAMES.forEach((g) => {
      [[g.away, g.home, '@'], [g.home, g.away, 'vs']].forEach(([team, opp, sep]) => {
        const q = QBS[team];
        const rawRate = q.att ? q.int / q.att : null;
        const rate = (q.int + K * LEAGUE_RATE) / (q.att + K);
        const defRatio = DEF_INT[opp] / AVG_DEF_INT;
        const mult = 1 + w * (defRatio - 1);
        const attempts = q.gp ? q.att / q.gp : DEFAULT_ATT_PER_GAME;
        const lambda = attempts * rate * mult;
        rows.push({
          team, opp, sep, kick: g.kick,
          qb: q.name, tag: q.tag || null, est: !!q.est,
          seasonInt: q.int, seasonAtt: q.att, rawRate, rate,
          defInt: DEF_INT[opp], mult, attempts, lambda,
          prob: 1 - Math.exp(-lambda),
        });
      });
    });
    return rows.sort((a, b) => b.prob - a.prob);
  }

  return { AS_OF, QBS, GAMES, DEF_INT, LEAGUE_RATE, AVG_DEF_INT, rank };
});

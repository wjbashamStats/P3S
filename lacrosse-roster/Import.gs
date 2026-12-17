/**
 * Roster Board — import players from the hand-built roster tabs.
 *
 * Reads the tabs listed in Settings ("Past tournament tab" / "Future tournament tab"),
 * including cell colours:
 *   purple = Elite, green = Starter, yellow = Bubble,
 *   red    = that team did not attend (skipped),
 *   orange = kept, no tier, listed for review.
 * Writes:
 *   - Current Players: one row per player (new players added, existing rows matched by name).
 *     Tier, Previous Tournaments and Import Notes are refreshed every run; other cells are
 *     only filled when blank, so your own edits stay.
 *   - Teams: a team per class block on the future tabs, if it doesn't exist yet.
 *   - Review: placements on the future tournaments, only where the board has none yet.
 *   - Import Review: merged spellings, skipped entries and things to check.
 */

var IMPORT_DEFAULTS = {
  past: ['Baltimore Fall Showdown', 'Legends', 'Autumn Classic', 'Gold Cup', 'OC Lax Classic',
    'Chesepeake Classic', 'Seaside Showdown', 'Fall Aloha', 'PILC Final', 'Carolina Final',
    'Philly Box Final', 'OC ROSTERS'],
  // tab → tournament name as it appears on the form
  future: [['Sandstorm', 'Sandstorm Lacrosse Festival'], ['The Arena', 'The Arena']],
  // tabs that are the same event (shown once under "Previous Tournaments")
  alias: { 'OC ROSTERS': 'OC Lax Classic' }
};

var TIER_NAMES = ['Elite', 'Starter', 'Bubble'];

/* ---------------- colour ---------------- */

function colourClass_(hex) {
  var m = /^#?([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i.exec(String(hex || ''));
  if (!m) return '';
  var r = parseInt(m[1], 16) / 255, g = parseInt(m[2], 16) / 255, b = parseInt(m[3], 16) / 255;
  var max = Math.max(r, g, b), min = Math.min(r, g, b), l = (max + min) / 2, d = max - min;
  if (d < 0.12) return '';                       // white / grey / black
  var s = d / (1 - Math.abs(2 * l - 1));
  if (s < 0.25) return '';
  var h = max === r ? ((g - b) / d) % 6 : max === g ? (b - r) / d + 2 : (r - g) / d + 4;
  h = (h * 60 + 360) % 360;
  if (h < 15 || h >= 345) return 'out';          // red
  if (h < 45) return 'orange';
  if (h < 72) return 'Bubble';                   // yellow
  if (h < 165) return 'Starter';                 // green
  if (h < 255) return '';                        // cyan / blue: no meaning
  return 'Elite';                                // purple / magenta
}

/* ---------------- text helpers ---------------- */

var POS_RE = /^(x\s+)?(lefty|righty|left|right)?\s*(attack|midfield|middie|mid|a\/m|defense|defence|d|lsm|ssdm|fo|fogo|face ?off|goalie|goalies|g|forward|transition|pole|d\/transition|lsm\/d|attack\/mid\w*|fo\/\w+|ssdm\/\w+|transition\/\w+|faceoff midfielder|midfielder|attack \(l\))(\s*[\/&]\s*\w+)*:?$/i;
var STOP_RE = /^(chopping block|options|waitlist|drops|possible|hopeful|alternates|personal invite|need|needs|min(imum)? need|unconfirmed|maybe'?s|bump downs|coaches)\b/i;
var JUNK_RE = /friend|maybe|\bteam\b|refund|payment|\bpaid\b|minimum|\bpoles?\b|shorties|\btotal\b|\bblock\b|\blist\b|\bson\b|brother|sister|\bdad\b|\bmom\b|options|waitlist|possible|hopeful|confirm|\bride\b|uniform|coach|expenses|\btbd\b|^none$|^name$|^position$|^email$|^player$|\blax\b|lacrosse|\bclub\b|homies|practice|schedule|message|scholarship|available|contacted/i;
var CLUB_RE = /lax|lacrosse|\blc\b|elite|\bnat|express|hawks|crabs|cherries|annapolis|\bsouth\b|reps|dmv|predators|preds|knights|zingos|peach ?state|dawgs|6ixers|next level|\bndp\b|\btrue\b|\b91\b|team ?91|igloo|yeti|tmlc|club blue|select|clippers|\bfca\b|red hots|wolfpack|top cal|mayhem|ascent|\bblc\b|resolute|rebels|mad ?dog|bucks|\bvlc\b|futures|saltwater|primetime|prostart|duke|shore2shore|hornets|bethesda|coastal|academy/i;

function normName_(s) {
  return String(s || '').toLowerCase()
    .replace(/\b(jr|sr|ii|iii|iv)\b\.?/g, '')
    .replace(/[^a-z ]/g, '').replace(/\s+/g, ' ').trim();
}

function titleCase_(s) {
  return s.replace(/\S+/g, function (w) {
    if (/^(jr|sr)\.?$/i.test(w)) return w.charAt(0).toUpperCase() + w.slice(1).toLowerCase();
    if (/^(ii|iii|iv)$/i.test(w)) return w.toUpperCase();
    if (/^[A-Z]{2,3}$/.test(w) && !/^(JAY|MAX|BEN|SAM|TY|LEO|GUS|ALI|ACE|JIM|TOM|DAN|ROB|ZAK|ZAC|KAI|ROY|NED|REX|EZE)$/.test(w)) return w;   // JJ, TJ, CJ, DJ, AJ, JR
    if (w === w.toLowerCase() || w === w.toUpperCase()) {
      return w.toLowerCase().replace(/(^|[-'’])([a-z])/g, function (m, p, c) { return p + c.toUpperCase(); })
        .replace(/^(mc|o’|o')([a-z])/, function (m, p, c) { return p.charAt(0).toUpperCase() + p.slice(1) + c.toUpperCase(); });
    }
    return w;
  });
}

/** "Roman Rueling D" → "Roman Rueling"; returns '' for anything that isn't a person. */
function cleanName_(v) {
  var s = String(v || '').replace(/[\t\u00a0]+/g, ' ').replace(/\*+|\?+/g, '').trim();
  if (!s || /@|https?:/i.test(s)) return '';
  s = s.split(/\s+-\s+|\s+–\s+|:\s/)[0];
  s = s.replace(/\([^)]*\)/g, ' ').replace(/\s+\+.*$/, '')
    .replace(/\s+(19|20)\d\d\b.*$/, '')
    .replace(/\s+(d|a|m|g|fo\/m|fo|lsm|ssdm|lsm\/d|a\/m|lefty|righty)$/i, '')
    .replace(/\s+/g, ' ').trim();
  if (!s || /\d|_/.test(s) || JUNK_RE.test(s) || POS_RE.test(s)) return '';
  var words = s.split(' ');
  if (words.length > 4) return '';
  if (!words.every(function (w) { return /^[A-Za-z][A-Za-z.'’\-]*$/.test(w); })) return '';
  return titleCase_(s);
}

function yearsFromHeader_(v) {
  var s = String(v || '').trim();
  // "2031", "2031.0", "2029/30", "2032/2033", "30/31 AA", "34/35" — never a bare "32"
  var m = /^20(\d{2})(?:\.0)?(?:\s*[\/\-]\s*(?:20)?(\d{2}))?(?:\s+[a-z]{1,3})?$/i.exec(s) ||
    /^(\d{2})\s*\/\s*(\d{2})(?:\s+[a-z]{1,3})?$/i.exec(s);
  if (!m) return null;
  var a = 2000 + Number(m[1]), b = m[2] ? 2000 + Number(m[2]) : a;
  if (a < 2026 || a > 2040 || b < a || b > 2040) return null;
  var ys = [];
  for (var y = a; y <= b; y++) ys.push(String(y));
  return ys;
}

function isPos_(v) { return POS_RE.test(String(v || '').trim()); }

function cleanPos_(v) {
  var s = String(v || '').trim().replace(/:$/, '');
  if (/^goalies?$/i.test(s)) return 'Goalie';
  return s.replace(/\s+/g, ' ');
}

/* ---------------- one tab → appearances ---------------- */

/**
 * values/bgs: 2-D arrays (display values, background hex).
 * Returns {apps: [...], skipped: [...]} where each app is
 * {name, raw, tab, row, col, years, team, pos, tier, colour, club}.
 */
function extractTab_(tabName, values, bgs) {
  var R = values.length, out = [], skipped = [];
  var cell = function (r, c) { return r < R && c >= 0 && values[r] && values[r][c] != null ? String(values[r][c]).trim() : ''; };
  var col = function (r, c) { return colourClass_(bgs[r] && bgs[r][c]); };

  // --- table layout: a header row with "Player" and "Grad Year" (OC ROSTERS) ---
  for (var hr = 0; hr < Math.min(R, 5); hr++) {
    var hdr = values[hr].map(function (x) { return String(x).trim().toLowerCase(); });
    var nc = hdr.indexOf('player'), yc = hdr.indexOf('grad year');
    if (nc >= 0 && yc >= 0) {
      var pc = hdr.indexOf('position'), cc = hdr.indexOf('club');
      for (var r = hr + 1; r < R; r++) {
        if (cell(r, nc).toLowerCase() === 'player') continue;
        var nm = cleanName_(cell(r, nc));
        if (!nm) { if (cell(r, nc)) skipped.push([tabName, cell(r, nc), 'not a player name']); continue; }
        var colour = col(r, nc);
        if (colour === 'out') continue;
        out.push({ name: nm, raw: cell(r, nc), tab: tabName, row: r + 1, col: nc + 1,
          years: yearsFromHeader_(cell(r, yc)) || [], team: cell(r, yc), pos: pc >= 0 ? cleanPos_(cell(r, pc)) : '',
          tier: TIER_NAMES.indexOf(colour) >= 0 ? colour : '', colour: colour, club: cc >= 0 ? cell(r, cc) : '' });
      }
      return { apps: out, skipped: skipped };
    }
  }

  // --- block layout: year headers in the first three rows ---
  var heads = [];
  for (var r0 = 0; r0 < Math.min(R, 3); r0++) {
    (values[r0] || []).forEach(function (v, c) {
      var ys = yearsFromHeader_(v);
      if (ys) heads.push({ r: r0, c: c, years: ys, label: String(v).trim().replace(/\.0$/, '') });
    });
  }
  heads.sort(function (a, b) { return a.c - b.c; });
  var width = Math.max.apply(null, values.map(function (row) { return row.length; }));

  heads.forEach(function (h, i) {
    var last = i + 1 < heads.length ? Math.max(h.c + 1, heads[i + 1].c - 1) : Math.min(width, h.c + 6);
    // a side list ("Hot Leads:", "Low Playing time:") ends the block
    for (var sc = h.c + 1; sc < last; sc++) {
      if ([0, 1, 2].some(function (r) { return /:\s*$/.test(cell(r, sc)) && !/^coaches:$/i.test(cell(r, sc)); })) { last = sc; break; }
    }
    var top = h.r + 1, scan = Math.min(R, top + 40);

    // roster column: the column in this block with the most (coloured) names
    var best = -1, bestScore = 0;
    for (var c = h.c; c < last; c++) {
      var score = 0;
      for (var r = top; r < scan; r++) {
        var nm = cleanName_(cell(r, c));
        if (!nm) continue;
        var k = col(r, c);
        if (k === 'out') continue;
        score += (k ? 3 : 0) + (nm.indexOf(' ') > 0 ? 1 : 0.4);
      }
      if (score > bestScore) { bestScore = score; best = c; }
    }
    if (best < 0 || bestScore < 3) return;

    // position column: next to the roster column, or the tab's first column
    var posCol = -1;
    [best - 1, best + 1, h.c - 1, 0].some(function (pc) {
      if (pc < 0) return false;
      var n = 0, p = 0;
      for (var r = top; r < scan; r++) { var v = cell(r, pc); if (v) { n++; if (isPos_(v)) p++; } }
      if (n >= 4 && p / n >= 0.5) { posCol = pc; return true; }
      return false;
    });

    var misses = 0, started = false;
    for (var r = top; r < R; r++) {
      var raw = cell(r, best), pv = posCol >= 0 ? cell(r, posCol) : '';
      if (STOP_RE.test(raw) || (posCol >= 0 && STOP_RE.test(pv))) break;
      if (/^(name|position|email|uniform size)$/i.test(raw) || yearsFromHeader_(raw)) {
        if (started) break; else continue;
      }
      if (posCol >= 0) {
        if (!isPos_(pv)) { if (started && ++misses >= 2) break; continue; }
      } else if (!raw) {
        if (started && ++misses >= 1) break; continue;
      }
      misses = 0;
      if (!raw) { started = true; continue; }
      started = true;
      var colour = col(r, best);
      if (colour === 'out') continue;                 // team / player did not attend
      var name = cleanName_(raw);
      if (!name) { skipped.push([tabName, raw, 'not a player name']); continue; }
      var club = cell(r, best + 1);
      out.push({ name: name, raw: raw, tab: tabName, row: r + 1, col: best + 1, years: h.years, team: h.label,
        pos: pv ? cleanPos_(pv) : '', tier: TIER_NAMES.indexOf(colour) >= 0 ? colour : '', colour: colour,
        club: club && CLUB_RE.test(club) && !/@/.test(club) ? club : '' });
    }
  });
  return { apps: out, skipped: skipped };
}

/* ---------------- merge appearances into players ---------------- */

function lev_(a, b) {
  if (a === b) return 0;
  var m = a.length, n = b.length, d = [], i, j;
  for (i = 0; i <= m; i++) { d[i] = [i]; }
  for (j = 0; j <= n; j++) d[0][j] = j;
  for (i = 1; i <= m; i++) for (j = 1; j <= n; j++)
    d[i][j] = Math.min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
  return d[m][n];
}

/**
 * tabs: [{name, values, bgs}] in workbook order (left = most recent).
 * cfg: {past: [tab], future: [[tab, tournament]], alias: {tab: label}}
 */
function buildPlayers_(tabs, cfg) {
  var futureMap = {};
  cfg.future.forEach(function (f) { futureMap[f[0]] = f[1]; });
  var order = {}, apps = [], skipped = [], review = [];
  tabs.forEach(function (t, i) {
    var isPast = cfg.past.indexOf(t.name) >= 0, isFut = !!futureMap[t.name];
    if (!isPast && !isFut) return;
    order[t.name] = i;
    var x = extractTab_(t.name, t.values, t.bgs);
    x.apps.forEach(function (a) { a.future = isFut; a.rank = i; apps.push(a); });
    skipped = skipped.concat(x.skipped);
  });

  // group by normalized full name
  var groups = {}, keys = [];
  apps.filter(function (a) { return a.name.indexOf(' ') > 0; }).forEach(function (a) {
    var k = normName_(a.name);
    if (!groups[k]) { groups[k] = []; keys.push(k); }
    groups[k].push(a);
  });
  var yearOf = function (list) {
    var c = {};
    list.forEach(function (a) { if (a.years.length === 1) c[a.years[0]] = (c[a.years[0]] || 0) + 1; });
    var best = '', n = 0;
    Object.keys(c).forEach(function (y) { if (c[y] > n) { n = c[y]; best = y; } });
    return best;
  };

  // merge near-identical spellings (same class, same last-name initial)
  keys.sort(function (a, b) { return groups[b].length - groups[a].length; });
  var merged = {};
  for (var i = 0; i < keys.length; i++) {
    var a = keys[i];
    if (merged[a]) continue;
    for (var j = i + 1; j < keys.length; j++) {
      var b = keys[j];
      if (merged[b]) continue;
      var la = a.split(' '), lb = b.split(' ');
      var ya = yearOf(groups[a]), yb = yearOf(groups[b]);
      if (ya && yb && ya !== yb) continue;
      var lastA = la[la.length - 1], lastB = lb[lb.length - 1];
      var dist = lev_(a.replace(/ /g, ''), b.replace(/ /g, ''));
      var ok = (lastA.charAt(0) === lastB.charAt(0) && dist <= (a.length >= 12 ? 2 : 1) && la[0].charAt(0) === lb[0].charAt(0))
        || (la[0] === lb[0] && lastA !== lastB && (lastA.indexOf(lastB) === 0 || lastB.indexOf(lastA) === 0) && Math.min(lastA.length, lastB.length) >= 4);
      if (!ok) continue;
      review.push(['Merged spellings', groups[a][0].name + '  ←  ' + groups[b][0].name, 'Check these are the same player']);
      groups[a] = groups[a].concat(groups[b]);
      merged[b] = a;
    }
  }

  // one-word entries ("Flynt", "Benito"): attach when exactly one player in that class
  // has that first name or surname
  apps.filter(function (a) { return a.name.indexOf(' ') < 0; }).forEach(function (a) {
    var w = normName_(a.name);
    var inClass = function (k) { var y = yearOf(groups[k]); return !a.years.length || !y || a.years.indexOf(y) >= 0; };
    var cands = keys.filter(function (k) { var p = k.split(' '); return !merged[k] && inClass(k) && p[0] === w; });
    if (!cands.length) cands = keys.filter(function (k) { var p = k.split(' '); return !merged[k] && inClass(k) && p[p.length - 1] === w; });
    if (cands.length === 1) groups[cands[0]].push(a);
    else skipped.push([a.tab, a.raw, cands.length ? 'one name only — could be ' + cands.length + ' players' : 'one name only — no match']);
  });

  // same surname + same class + same first initial, not merged: possibly the same kid (Jax / Jackson)
  var live = keys.filter(function (k) { return !merged[k]; });
  for (var x = 0; x < live.length; x++) for (var y = x + 1; y < live.length; y++) {
    var pa = live[x].split(' '), pb = live[y].split(' ');
    if (pa[pa.length - 1] !== pb[pb.length - 1] || pa[0].charAt(0) !== pb[0].charAt(0)) continue;
    var ya2 = yearOf(groups[live[x]]), yb2 = yearOf(groups[live[y]]);
    if (ya2 && yb2 && ya2 !== yb2) continue;
    review.push(['Possible duplicate (not merged)', groups[live[x]][0].name + '  /  ' + groups[live[y]][0].name, 'Same surname and class — merge by hand if it is one player']);
  }

  var players = [];
  keys.forEach(function (k) {
    if (merged[k]) return;
    var list = groups[k].slice().sort(function (x, y) { return x.rank - y.rank; });   // most recent first
    var spell = {};
    list.forEach(function (a) { if (a.name.indexOf(' ') > 0) spell[a.name] = (spell[a.name] || 0) + 1; });
    var name = Object.keys(spell).sort(function (x, y) { return spell[y] - spell[x] || y.length - x.length; })[0];
    var past = [], seen = {};
    list.filter(function (a) { return !a.future; }).forEach(function (a) {
      var label = cfg.alias[a.tab] || a.tab;
      if (!seen[label]) { seen[label] = 1; past.push({ label: label, tier: a.tier, rank: order[a.tab] }); }
    });
    var fut = {};
    list.filter(function (a) { return a.future; }).forEach(function (a) {
      var t = futureMap[a.tab];
      if (!fut[t]) fut[t] = { team: a.team, tier: a.tier, colour: a.colour };
    });
    var tierSrc = list.filter(function (a) { return a.tier; })[0];
    var orange = list.filter(function (a) { return a.colour === 'orange'; }).map(function (a) { return a.tab; });
    var ys = {}, year = yearOf(list);
    list.forEach(function (a) { if (a.years.length === 1) ys[a.years[0]] = 1; });
    var notes = [];
    if (Object.keys(ys).length > 1) notes.push('Listed in classes ' + Object.keys(ys).sort().join(' and ') + '; using ' + year);
    if (!year) {
      var shared = list.filter(function (a) { return a.years.length > 1; }).map(function (a) { return a.team; });
      if (shared.length) notes.push('Class not certain: was on a ' + shared[0] + ' team');
    }
    if (orange.length) notes.push('Orange on ' + orange.filter(function (x, i) { return orange.indexOf(x) === i; }).join(', '));
    var pos = (list.filter(function (a) { return a.pos; })[0] || {}).pos || '';
    var club = (list.filter(function (a) { return a.club; })[0] || {}).club || '';
    players.push({
      name: name, key: normName_(name), year: year, pos: pos, club: club,
      tier: tierSrc ? tierSrc.tier : '', tierFrom: tierSrc ? tierSrc.tab : '',
      past: past, future: fut, notes: notes.join('; ')
    });
    if (Object.keys(ys).length > 1) review.push(['Class differs between tabs', name, notes[0]]);
    if (orange.length) review.push(['Orange (no tier given)', name, 'On ' + orange.join(', ')]);
  });
  players.sort(function (a, b) { return (a.year || '9999').localeCompare(b.year || '9999') || a.name.localeCompare(b.name); });
  skipped.forEach(function (s) { review.push(['Skipped from ' + s[0], s[1], s[2]]); });
  return { players: players, review: review };
}

/* ---------------- Google Sheets glue ---------------- */

function importConfig_(ss) {
  var st = ss.getSheetByName(SH.settings);
  var v = st.getDataRange().getDisplayValues();
  var past = [], future = [], alias = {};
  v.forEach(function (row) {
    if (/^past tournament tab$/i.test(row[0]) && row[1]) { past.push(row[1]); if (row[2]) alias[row[1]] = row[2]; }
    if (/^future tournament tab$/i.test(row[0]) && row[1]) future.push([row[1], row[2] || row[1]]);
  });
  if (!past.length && !future.length) {
    var rows = [];
    IMPORT_DEFAULTS.past.forEach(function (t) { rows.push(['Past tournament tab', t, IMPORT_DEFAULTS.alias[t] || '']); });
    IMPORT_DEFAULTS.future.forEach(function (f) { rows.push(['Future tournament tab', f[0], f[1]]); });
    st.getRange(st.getLastRow() + 1, 1, rows.length, 3).setValues(rows);
    st.getRange(1, 3).setValue('Shown as / tournament on form');
    return { past: IMPORT_DEFAULTS.past, future: IMPORT_DEFAULTS.future, alias: IMPORT_DEFAULTS.alias };
  }
  return { past: past, future: future, alias: alias };
}

function importRostersMenu() {
  var r = importRosters();
  SpreadsheetApp.getUi().alert('Imported ' + r.total + ' players from ' + r.tabs + ' roster tabs.\n\n' +
    r.added + ' added to Current Players, ' + r.updated + ' already there were updated.\n' +
    r.placed + ' placements added for ' + r.futureNames.join(' and ') + '.\n\n' +
    'Check the "Import Review" tab for merged spellings and skipped entries.');
}

function importRosters() {
  var ss = SpreadsheetApp.getActive();
  ensure_(ss);
  var cfg = importConfig_(ss);
  var tabs = [];
  ss.getSheets().forEach(function (sh) {
    var n = sh.getName();
    if (cfg.past.indexOf(n) < 0 && !cfg.future.some(function (f) { return f[0] === n; })) return;
    var rg = sh.getRange(1, 1, Math.max(1, Math.min(sh.getLastRow(), 400)), Math.max(1, sh.getLastColumn()));
    tabs.push({ name: n, values: rg.getDisplayValues(), bgs: rg.getBackgrounds() });
  });
  var built = buildPlayers_(tabs, cfg);
  return withLock_(function () { return writeImport_(ss, built, cfg, tabs.length); });
}

function writeImport_(ss, built, cfg, tabCount) {
  var sh = ss.getSheetByName(SH.current);
  // make sure the import columns exist
  var headers = sh.getRange(1, 1, 1, Math.max(1, sh.getLastColumn())).getDisplayValues()[0];
  ['Tier', 'Height', 'Weight', 'Previous Tournaments', 'Import Notes'].forEach(function (h) {
    if (headers.indexOf(h) < 0) { headers.push(h); }
  });
  sh.getRange(1, 1, 1, headers.length).setValues([headers]).setFontWeight('bold');
  var H = {};
  headers.forEach(function (h, i) { H[h] = i; });
  var idx = mapHeaders_(headers.slice(1));
  var colOf = function (k) { return idx[k] !== undefined ? idx[k] + 1 : -1; };

  var last = sh.getLastRow();
  var data = last > 1 ? sh.getRange(2, 1, last - 1, headers.length).getValues() : [];
  var byName = {};
  data.forEach(function (row, i) { var k = normName_(row[colOf('name')]); if (k) byName[k] = i; });

  var added = 0, updated = 0;
  var fill = function (row, k, v) { var c = colOf(k); if (c >= 0 && v && !String(row[c]).trim()) row[c] = v; };
  built.players.forEach(function (p) {
    var i = byName[p.key], row;
    if (i === undefined) {
      row = headers.map(function () { return ''; });
      row[0] = Utilities.getUuid().slice(0, 8);
      row[colOf('name')] = p.name;
      data.push(row); byName[p.key] = data.length - 1; added++;
    } else { row = data[i]; updated++; }
    fill(row, 'grad', p.year);
    fill(row, 'pos', p.pos);
    fill(row, 'club', p.club);
    fill(row, 'hand', /lefty|\blefty?\b|\(l\)/i.test(p.pos) ? 'Left Handed' : '');
    fill(row, 'tourn', Object.keys(p.future).join(', '));
    row[H['Tier']] = p.tier;
    row[H['Previous Tournaments']] = p.past.map(function (x) { return x.label; }).join(', ');
    row[H['Import Notes']] = p.notes;
  });
  if (data.length) {
    var rg = sh.getRange(2, 1, data.length, headers.length);
    rg.setNumberFormat('@');
    rg.setValues(data.map(function (r) { return r.map(function (v) { return v == null ? '' : String(v); }); }));
  }

  // teams for the future tabs' class blocks
  var teams = readTeams_(ss), have = {};
  teams.forEach(function (t) { have[t.name] = 1; });
  built.players.forEach(function (p) {
    Object.keys(p.future).forEach(function (t) {
      var team = p.future[t].team;
      if (team && !have[team]) {
        have[team] = 1;
        teams.push({ name: team, classes: yearsFromHeader_(team) || [] });
      }
    });
  });
  teams.sort(function (a, b) { return a.name.localeCompare(b.name); });
  writeTable_(ss.getSheetByName(SH.teams), teams.map(function (t) { return [t.name, t.classes.join(', ')]; }), 2);

  // placements on future tournaments (only where the board has none yet)
  var rv = ss.getSheetByName(SH.review);
  var rvVals = rv.getDataRange().getDisplayValues(), rvRow = {};
  for (var r = 1; r < rvVals.length; r++) rvRow[rvVals[r][0]] = r;
  var placed = 0, newRows = [];
  data.forEach(function (row) {
    var p = built.players.filter(function (x) { return x.key === normName_(row[colOf('name')]); })[0];
    if (!p || !Object.keys(p.future).length) return;
    var key = 'C:' + row[0];
    var pl = {};
    if (rvRow[key] !== undefined) { try { pl = JSON.parse(rvVals[rvRow[key]][9] || '{}'); } catch (e) { pl = {}; } }
    var changed = false;
    Object.keys(p.future).forEach(function (t) {
      if (!pl[t] && p.future[t].team) { pl[t] = p.future[t].team; changed = true; placed++; }
    });
    if (!changed) return;
    if (rvRow[key] !== undefined) {
      var cell = rv.getRange(rvRow[key] + 1, 10);
      cell.setNumberFormat('@');
      cell.setValue(JSON.stringify(pl));
    } else {
      newRows.push([key, p.name, 'Current player', '', '', '', '', '', 'New', JSON.stringify(pl), '', now_(), 'Roster import']);
    }
  });
  if (newRows.length) {
    var nr = rv.getRange(rv.getLastRow() + 1, 1, newRows.length, REVIEW_HEADERS.length);
    nr.setNumberFormat('@');
    nr.setValues(newRows);
  }

  // review tab
  var irv = ss.getSheetByName('Import Review') || ss.insertSheet('Import Review');
  irv.clear();
  var rows = [['What', 'Player / entry', 'Detail']].concat(built.review.length ? built.review : [['Nothing to check', '', '']]);
  irv.getRange(1, 1, rows.length, 3).setValues(rows);
  irv.getRange(1, 1, 1, 3).setFontWeight('bold');
  irv.setFrozenRows(1);

  return { total: built.players.length, added: added, updated: updated, placed: placed, tabs: tabCount,
    futureNames: cfg.future.map(function (f) { return f[1]; }) };
}

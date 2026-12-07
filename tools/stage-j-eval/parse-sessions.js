#!/usr/bin/env node
'use strict';

/*
 * Stage J eval — parse Claude Code session JSONL into per-run metrics
 * and a per-condition comparison report.
 *
 * Usage:
 *   node parse-sessions.js init  --tasks tasks.json [--conditions A,B,C,D] [--reps 2] [--out runs.csv]
 *   node parse-sessions.js parse --tasks tasks.json --runs runs.csv
 *                                [--projects ~/.claude/projects] [--baseline B]
 *                                [--threshold 0.15] [--out <dir>]
 *
 * Sessions are located by `session_id` in runs.csv, or (when empty) by the
 * marker `[EVAL:<run_id>]` that must appear in the first prompt of the run.
 */

const fs = require('fs');
const path = require('path');
const os = require('os');

// ---------- args ----------

function parseArgs(argv) {
  const out = { _: [] };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a.startsWith('--')) {
      const key = a.slice(2);
      const next = argv[i + 1];
      if (next === undefined || next.startsWith('--')) out[key] = true;
      else { out[key] = next; i++; }
    } else out._.push(a);
  }
  return out;
}

function expandHome(p) {
  return p && p.startsWith('~') ? path.join(os.homedir(), p.slice(1)) : p;
}

function die(msg) {
  process.stderr.write(`error: ${msg}\n`);
  process.exit(1);
}

// ---------- csv ----------

function parseCsv(text) {
  const rows = [];
  let row = [];
  let f = '';
  let q = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (q) {
      if (c === '"') {
        if (text[i + 1] === '"') { f += '"'; i++; } else q = false;
      } else f += c;
    } else if (c === '"') q = true;
    else if (c === ',') { row.push(f); f = ''; }
    else if (c === '\n') { row.push(f); rows.push(row); row = []; f = ''; }
    else if (c !== '\r') f += c;
  }
  if (f !== '' || row.length) { row.push(f); rows.push(row); }
  const data = rows.filter((r) => r.some((x) => x.trim() !== ''));
  if (!data.length) return [];
  const header = data[0].map((h) => h.trim());
  return data
    .slice(1)
    .filter((r) => !r[0].trim().startsWith('#'))
    .map((r) => Object.fromEntries(header.map((h, i) => [h, (r[i] || '').trim()])));
}

function toCsv(rows, cols) {
  const esc = (v) => {
    const s = v === undefined || v === null ? '' : String(v);
    return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  return [cols.join(','), ...rows.map((r) => cols.map((c) => esc(r[c])).join(','))].join('\n') + '\n';
}

// ---------- stats ----------

function median(xs) {
  const v = xs.filter((x) => typeof x === 'number' && !Number.isNaN(x)).sort((a, b) => a - b);
  if (!v.length) return NaN;
  const m = Math.floor(v.length / 2);
  return v.length % 2 ? v[m] : (v[m - 1] + v[m]) / 2;
}

function mean(xs) {
  const v = xs.filter((x) => typeof x === 'number' && !Number.isNaN(x));
  return v.length ? v.reduce((a, b) => a + b, 0) / v.length : NaN;
}

function fmt(x, digits = 0) {
  if (typeof x !== 'number' || Number.isNaN(x)) return '–';
  return x.toLocaleString('en-US', { maximumFractionDigits: digits, minimumFractionDigits: digits });
}

function pct(x) {
  if (typeof x !== 'number' || Number.isNaN(x)) return '–';
  return `${x >= 0 ? '+' : ''}${(x * 100).toFixed(1)}%`;
}

// ---------- session discovery ----------

function projectDirs(root) {
  if (!fs.existsSync(root)) die(`projects dir not found: ${root}`);
  return fs
    .readdirSync(root, { withFileTypes: true })
    .filter((d) => d.isDirectory())
    .map((d) => path.join(root, d.name));
}

function walkJsonl(dir) {
  const out = [];
  if (!fs.existsSync(dir)) return out;
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) out.push(...walkJsonl(p));
    else if (e.name.endsWith('.jsonl')) out.push(p);
  }
  return out;
}

function readLines(file) {
  const out = [];
  for (const line of fs.readFileSync(file, 'utf8').split('\n')) {
    if (!line.trim()) continue;
    try { out.push(JSON.parse(line)); } catch (_) { /* partial line */ }
  }
  return out;
}

function userPromptText(d) {
  if (d.type !== 'user' || d.isMeta || !d.message) return '';
  const c = d.message.content;
  if (typeof c === 'string') return c;
  if (Array.isArray(c)) return c.filter((b) => b.type === 'text').map((b) => b.text).join('\n');
  return '';
}

function buildMarkerIndex(root, markers) {
  const found = new Map(); // marker -> [{file, mtime}]
  if (!markers.length) return found;
  for (const dir of projectDirs(root)) {
    for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
      if (!e.isFile() || !e.name.endsWith('.jsonl')) continue;
      const file = path.join(dir, e.name);
      const raw = fs.readFileSync(file, 'utf8');
      const hits = markers.filter((m) => raw.includes(m));
      if (!hits.length) continue;
      const prompts = readLines(file).map(userPromptText).filter(Boolean);
      for (const m of hits) {
        if (!prompts.some((p) => p.includes(m))) continue; // only typed prompts count
        if (!found.has(m)) found.set(m, []);
        found.get(m).push({ file, mtime: fs.statSync(file).mtimeMs });
      }
    }
  }
  return found;
}

function sessionFiles(mainFile) {
  // main transcript + any subagent transcripts stored under <session-id>/
  const dir = mainFile.replace(/\.jsonl$/, '');
  return [mainFile, ...walkJsonl(dir)];
}

// ---------- analysis ----------

const CONTEXT_PATTERNS = [/AGENTS\.md/, /CLAUDE\.md/, /(^|\/)reconstruction\//, /\.bubat-r\//];
const EXPLORE_TOOLS = new Set(['Read', 'Grep', 'Glob', 'LS', 'LSP']);
const EDIT_TOOLS = new Set(['Edit', 'Write', 'MultiEdit', 'NotebookEdit']);
const DELEGATE_TOOLS = new Set(['Agent', 'Task']);
const BASH_EXPLORE = /(^|[\s;&|(])(cat|grep|rg|find|ls|head|tail|sed|awk|tree|less|wc|ast-index|git (log|show|grep|blame))\b/;

function toolTarget(t) {
  const i = t.input || {};
  return String(i.file_path || i.path || i.notebook_path || i.pattern || i.command || '');
}

function isRelevant(t, relevant) {
  const s = JSON.stringify(t.input || {});
  return relevant.some((p) => p && s.includes(p));
}

function isContext(t) {
  return CONTEXT_PATTERNS.some((re) => re.test(toolTarget(t)));
}

function isExplore(t) {
  if (EXPLORE_TOOLS.has(t.name)) return true;
  if (t.name === 'Bash') return BASH_EXPLORE.test(String((t.input || {}).command || ''));
  return false;
}

function analyze(files, task) {
  const seenMsg = new Set();
  const seenTool = new Set();
  const tok = { input: 0, cacheCreate5m: 0, cacheCreate1h: 0, cacheRead: 0, output: 0 };
  let turns = 0;
  let toolErrors = 0;
  let tsMin = Infinity;
  let tsMax = -Infinity;
  const tools = [];

  for (const file of files) {
    for (const d of readLines(file)) {
      const ts = d.timestamp ? Date.parse(d.timestamp) : NaN;
      if (!Number.isNaN(ts) && (d.type === 'user' || d.type === 'assistant')) {
        tsMin = Math.min(tsMin, ts);
        tsMax = Math.max(tsMax, ts);
      }
      if (d.type === 'assistant' && d.message) {
        const m = d.message;
        const id = m.id || d.uuid;
        if (!seenMsg.has(id)) {
          seenMsg.add(id);
          turns++;
          const u = m.usage || {};
          const cc = u.cache_creation || {};
          const cc1h = cc.ephemeral_1h_input_tokens || 0;
          const ccTotal = u.cache_creation_input_tokens || 0;
          tok.input += u.input_tokens || 0;
          tok.cacheCreate1h += cc1h;
          tok.cacheCreate5m += Math.max(0, ccTotal - cc1h);
          tok.cacheRead += u.cache_read_input_tokens || 0;
          tok.output += u.output_tokens || 0;
        }
        for (const c of Array.isArray(m.content) ? m.content : []) {
          if (c.type !== 'tool_use' || seenTool.has(c.id)) continue;
          seenTool.add(c.id);
          tools.push({ name: c.name, input: c.input, ts, sidechain: !!d.isSidechain });
        }
      }
      if (d.type === 'user' && d.message && Array.isArray(d.message.content)) {
        for (const c of d.message.content) if (c.type === 'tool_result' && c.is_error) toolErrors++;
      }
    }
  }

  tools.sort((a, b) => (a.ts || 0) - (b.ts || 0));
  const relevant = (task && task.relevant_paths) || [];

  let exploreCalls = 0;
  let exploreBeforeRelevant = null;
  let contextReads = 0;
  let agentsMdReads = 0;
  let edits = 0;
  let editsRelevant = 0;
  let delegations = 0;
  const readFiles = new Set();
  const irrelevantReads = new Set();

  for (const t of tools) {
    const rel = isRelevant(t, relevant);
    const ctx = isContext(t);
    if (DELEGATE_TOOLS.has(t.name)) delegations++;
    if (EDIT_TOOLS.has(t.name)) {
      edits++;
      if (rel) editsRelevant++;
    }
    if (rel && exploreBeforeRelevant === null) exploreBeforeRelevant = exploreCalls;
    if (isExplore(t)) {
      exploreCalls++;
      if (ctx) contextReads++;
      if (/AGENTS\.md/.test(toolTarget(t))) agentsMdReads++;
      if (t.name === 'Read') {
        const f = (t.input || {}).file_path;
        if (f) {
          readFiles.add(f);
          if (!rel && !ctx) irrelevantReads.add(f);
        }
      }
    }
  }

  // relative to base input price: 5m cache write 1.25x, 1h cache write 2x, cache read 0.1x, output 5x
  const costUnits =
    tok.input + 1.25 * tok.cacheCreate5m + 2 * tok.cacheCreate1h + 0.1 * tok.cacheRead + 5 * tok.output;

  return {
    turns,
    input_tokens: tok.input,
    cache_create_tokens: tok.cacheCreate5m + tok.cacheCreate1h,
    cache_read_tokens: tok.cacheRead,
    output_tokens: tok.output,
    context_tokens: tok.input + tok.cacheCreate5m + tok.cacheCreate1h + tok.cacheRead,
    cost_units: Math.round(costUnits),
    tool_calls: tools.length,
    explore_calls: exploreCalls,
    explore_before_relevant: exploreBeforeRelevant === null ? '' : exploreBeforeRelevant,
    relevant_touched: exploreBeforeRelevant !== null ? 1 : 0,
    files_read: readFiles.size,
    irrelevant_reads: irrelevantReads.size,
    context_reads: contextReads,
    agents_md_reads: agentsMdReads,
    edits,
    edits_relevant: editsRelevant,
    delegations,
    tool_errors: toolErrors,
    duration_s: Number.isFinite(tsMax - tsMin) ? Math.round((tsMax - tsMin) / 1000) : '',
  };
}

// ---------- report ----------

const METRIC_COLS = [
  'turns', 'input_tokens', 'cache_create_tokens', 'cache_read_tokens', 'output_tokens',
  'context_tokens', 'cost_units', 'tool_calls', 'explore_calls', 'explore_before_relevant',
  'relevant_touched', 'files_read', 'irrelevant_reads', 'context_reads', 'agents_md_reads',
  'edits', 'edits_relevant', 'delegations', 'tool_errors', 'duration_s',
];

function num(v) {
  if (v === '' || v === undefined || v === null) return NaN;
  const n = Number(v);
  return Number.isNaN(n) ? NaN : n;
}

function buildReport(results, opts) {
  const { baseline, threshold } = opts;
  const evalRuns = results.filter((r) => r.found && !/^COST/i.test(r.condition));
  const costRuns = results.filter((r) => r.found && /^COST/i.test(r.condition));
  const conditions = [...new Set(evalRuns.map((r) => r.condition))].sort();
  const taskIds = [...new Set(evalRuns.map((r) => r.task_id))].sort();
  const L = [];

  L.push('# Stage J Eval Report', '');
  L.push(`Generated: ${new Date().toISOString()}`, '');
  L.push(`Runs parsed: ${evalRuns.length} eval + ${costRuns.length} cost · missing: ${results.filter((r) => !r.found).length}`, '');

  const missing = results.filter((r) => !r.found);
  if (missing.length) {
    L.push('## Missing sessions', '');
    for (const r of missing) L.push(`- \`${r.run_id}\` — ${r.reason}`);
    L.push('');
  }

  const empty = results.filter((r) => r.found && !r.turns);
  if (empty.length) {
    L.push(`> ⚠️ Sesi tanpa assistant turn (cost 0, kemungkinan salah session/marker): ${empty.map((r) => `\`${r.run_id}\``).join(', ')}`, '');
  }

  const unscored = evalRuns.filter((r) => r.score === '');
  if (unscored.length) {
    L.push(`> ⚠️ ${unscored.length} run belum di-score (kolom \`score\` kosong). Score & false_claims wajib diisi sebelum keputusan.`, '');
  }

  // per condition
  L.push('## Per Condition (median per run)', '');
  L.push('| Cond | n | cost_units | context_tok | output_tok | explore | explore→relevant | relevant hit | irrelevant reads | AGENTS.md reads | score (mean, 0–2) | false claims (sum) | duration s |');
  L.push('|---|---|---|---|---|---|---|---|---|---|---|---|---|');
  const byCond = {};
  for (const c of conditions) {
    const rs = evalRuns.filter((r) => r.condition === c);
    const col = (k) => rs.map((r) => num(r[k]));
    byCond[c] = {
      n: rs.length,
      cost: median(col('cost_units')),
      score: mean(col('score')),
      falseClaims: col('false_claims').filter((x) => !Number.isNaN(x)).reduce((a, b) => a + b, 0),
    };
    L.push(
      `| ${c} | ${rs.length} | ${fmt(median(col('cost_units')))} | ${fmt(median(col('context_tokens')))} | ${fmt(median(col('output_tokens')))} | ${fmt(median(col('explore_calls')))} | ${fmt(median(col('explore_before_relevant')))} | ${fmt(mean(col('relevant_touched')) * 100)}% | ${fmt(median(col('irrelevant_reads')))} | ${fmt(median(col('agents_md_reads')))} | ${fmt(byCond[c].score, 2)} | ${byCond[c].falseClaims} | ${fmt(median(col('duration_s')))} |`
    );
  }
  L.push('');

  // per task ratios vs baseline
  const ratio = {}; // cond -> [ratios per task]
  const scoreDelta = {};
  if (conditions.includes(baseline)) {
    L.push(`## Per Task — cost_units vs baseline \`${baseline}\``, '');
    L.push(`| Task | ${conditions.join(' | ')} |`);
    L.push(`|---|${conditions.map(() => '---').join('|')}|`);
    for (const t of taskIds) {
      const med = (c, k) => median(evalRuns.filter((r) => r.task_id === t && r.condition === c).map((r) => num(r[k])));
      const base = med(baseline, 'cost_units');
      const baseScore = mean(evalRuns.filter((r) => r.task_id === t && r.condition === baseline).map((r) => num(r.score)));
      const cells = conditions.map((c) => {
        const v = med(c, 'cost_units');
        if (Number.isNaN(v) || Number.isNaN(base) || base === 0) return fmt(v);
        const r = v / base;
        (ratio[c] = ratio[c] || []).push(r);
        const s = mean(evalRuns.filter((x) => x.task_id === t && x.condition === c).map((x) => num(x.score)));
        if (!Number.isNaN(s) && !Number.isNaN(baseScore)) (scoreDelta[c] = scoreDelta[c] || []).push(s - baseScore);
        return c === baseline ? fmt(v) : `${fmt(v)} (${pct(r - 1)})`;
      });
      L.push(`| ${t} | ${cells.join(' | ')} |`);
    }
    L.push('');

    L.push(`## Summary vs \`${baseline}\` (median of per-task ratios)`, '');
    L.push('| Cond | cost change | score Δ (mean) |');
    L.push('|---|---|---|');
    for (const c of conditions) {
      if (c === baseline) continue;
      L.push(`| ${c} | ${pct(median(ratio[c] || []) - 1)} | ${fmt(mean(scoreDelta[c] || []), 2)} |`);
    }
    L.push('');
  } else {
    L.push(`> Baseline \`${baseline}\` tidak ada di data — perbandingan per task dilewati.`, '');
  }

  // cost / break-even
  if (costRuns.length) {
    L.push('## Stage J Cost', '');
    L.push('| Run | Condition | cost_units | context_tok | output_tok |');
    L.push('|---|---|---|---|---|');
    for (const r of costRuns) {
      L.push(`| ${r.run_id} | ${r.condition} | ${fmt(num(r.cost_units))} | ${fmt(num(r.context_tokens))} | ${fmt(num(r.output_tokens))} |`);
    }
    L.push('');
  }

  // decision
  L.push('## Decision Hints', '');
  const hints = [];
  const saving = (c) => (ratio[c] ? 1 - median(ratio[c]) : NaN);
  const dScore = (c) => mean(scoreDelta[c] || []);
  if (conditions.includes('C') && baseline === 'B') {
    const s = saving('C');
    const ds = dScore('C');
    if (!Number.isNaN(s)) {
      const costTxt = `cost C vs B ${pct(-s)}, score Δ ${Number.isNaN(ds) ? '– (belum di-score)' : fmt(ds, 2)}`;
      const scoreUp = ds > 0.1;
      const scoreDown = ds < -0.1;
      if (Number.isNaN(ds)) {
        hints.push(`${costTxt} → score belum lengkap, keputusan ditunda.`);
      } else if (s >= threshold && !scoreDown) {
        hints.push(`${costTxt} → Stage J **memberi nilai tambah** (lebih murah, akurasi tidak turun).`);
      } else if (scoreUp && s < 0) {
        hints.push(`${costTxt} → **trade-off**: akurasi naik tapi biaya naik. Nilai bila error di area ini mahal.`);
      } else if (scoreUp) {
        hints.push(`${costTxt} → Stage J **memberi nilai tambah** lewat akurasi.`);
      } else {
        hints.push(`${costTxt} → Stage J **tidak memberi nilai tambah signifikan** di atas artifacts (hemat < ${pct(threshold)}). Jadikan opsional / pertimbangkan D.`);
      }
    }
    if (byCond.C && byCond.B && byCond.C.falseClaims > byCond.B.falseClaims) {
      hints.push(`⚠️ False claims C (${byCond.C.falseClaims}) > B (${byCond.B.falseClaims}) → cek staleness / overclaim di child AGENTS.md.`);
    }
    const totalCost = costRuns.reduce((a, r) => a + num(r.cost_units || 0), 0);
    const perTaskSaving = byCond.B && byCond.C ? byCond.B.cost - byCond.C.cost : NaN;
    if (costRuns.length && perTaskSaving > 0) {
      hints.push(`Break-even: biaya J ${fmt(totalCost)} units ÷ hemat ${fmt(perTaskSaving)} units/task ≈ **${fmt(totalCost / perTaskSaving, 1)} task**.`);
    } else if (costRuns.length) {
      hints.push('Break-even: tidak tercapai (C tidak lebih murah dari B per task).');
    }
  }
  if (conditions.includes('C') && conditions.includes('D') && byCond.C && byCond.D) {
    const diff = (byCond.D.cost - byCond.C.cost) / byCond.C.cost;
    const ds = byCond.D.score - byCond.C.score;
    if (Number.isNaN(ds) || Number.isNaN(diff)) {
      hints.push(`D vs C: cost ${pct(diff)}, score belum lengkap → keputusan child docs ditunda.`);
    } else if (Math.abs(diff) < 0.1 && ds >= -0.1) {
      hints.push(`D ≈ C (cost ${pct(diff)}, score Δ ${fmt(ds, 2)}) → **child AGENTS.md tidak perlu**, root index cukup.`);
    } else {
      hints.push(`D vs C: cost ${pct(diff)}, score Δ ${fmt(ds, 2)} → child docs ${ds < -0.1 || diff > 0.1 ? 'memberi nilai' : 'tidak jelas nilainya'}.`);
    }
  }
  const lowN = conditions.filter((c) => byCond[c].n < 6);
  if (lowN.length) hints.push(`n kecil di ${lowN.join(', ')} (< 6 run) → hasil indikatif saja.`);
  if (!hints.length) hints.push('Tidak cukup data untuk hint (butuh kondisi B dan C).');
  for (const h of hints) L.push(`- ${h}`);
  L.push('');
  return L.join('\n');
}

// ---------- commands ----------

function loadTasks(file) {
  if (!file) die('--tasks required');
  const j = JSON.parse(fs.readFileSync(expandHome(file), 'utf8'));
  const tasks = Array.isArray(j) ? j : j.tasks;
  if (!Array.isArray(tasks)) die('tasks file must be an array or { tasks: [...] }');
  return Object.fromEntries(tasks.map((t) => [t.id, t]));
}

function shuffle(a, seed) {
  let s = seed;
  const rnd = () => ((s = (s * 1103515245 + 12345) % 2147483648) / 2147483648);
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(rnd() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

function cmdInit(args) {
  const tasks = loadTasks(args.tasks);
  const conds = String(args.conditions || 'A,B,C,D').split(',').map((s) => s.trim()).filter(Boolean);
  const reps = Number(args.reps || 2);
  const out = expandHome(args.out || 'runs.csv');
  if (fs.existsSync(out) && !args.force) die(`${out} exists (use --force to overwrite)`);
  const rows = [];
  for (const id of Object.keys(tasks)) {
    for (const c of conds) {
      for (let r = 1; r <= reps; r++) {
        rows.push({ run_id: `${id}-${c}-r${r}`, task_id: id, condition: c, rep: r });
      }
    }
  }
  shuffle(rows, Number(args.seed || 42)).forEach((r, i) => { r.order = i + 1; });
  rows.push({ run_id: 'COST-J-generate', task_id: '', condition: 'COST-J', rep: 1, order: '' });
  rows.push({ run_id: 'COST-J-refresh-1', task_id: '', condition: 'COST-REFRESH', rep: 1, order: '' });
  const cols = ['order', 'run_id', 'task_id', 'condition', 'rep', 'session_id', 'score', 'false_claims', 'notes'];
  fs.writeFileSync(out, toCsv(rows, cols));
  process.stdout.write(`wrote ${rows.length} rows to ${out} (run in 'order' column order; marker: [EVAL:<run_id>])\n`);
}

function cmdParse(args) {
  const tasks = loadTasks(args.tasks);
  if (!args.runs) die('--runs required');
  const runsFile = expandHome(args.runs);
  const runs = parseCsv(fs.readFileSync(runsFile, 'utf8'));
  const root = expandHome(args.projects || '~/.claude/projects');
  const outDir = expandHome(args.out || path.dirname(runsFile));
  const baseline = args.baseline || 'B';
  const threshold = Number(args.threshold || 0.15);

  const markers = runs.filter((r) => !r.session_id).map((r) => `[EVAL:${r.run_id}]`);
  const markerIndex = buildMarkerIndex(root, markers);
  const dirs = projectDirs(root);

  const results = runs.map((r) => {
    let main = null;
    let reason = '';
    if (r.session_id) {
      main = dirs.map((d) => path.join(d, `${r.session_id}.jsonl`)).find((f) => fs.existsSync(f)) || null;
      if (!main) reason = `session_id ${r.session_id} not found`;
    } else {
      const hits = markerIndex.get(`[EVAL:${r.run_id}]`) || [];
      if (hits.length) {
        hits.sort((a, b) => b.mtime - a.mtime);
        main = hits[0].file;
        if (hits.length > 1) process.stderr.write(`warn: ${r.run_id} matched ${hits.length} sessions, using latest\n`);
      } else reason = 'no session with marker in prompt';
    }
    if (!main) return { ...r, found: false, reason };
    const task = tasks[r.task_id];
    if (r.task_id && !task) process.stderr.write(`warn: task ${r.task_id} not in tasks file\n`);
    const m = analyze(sessionFiles(main), task);
    return { ...r, session_file: main, found: true, ...m };
  });

  fs.mkdirSync(outDir, { recursive: true });
  const cols = ['run_id', 'task_id', 'condition', 'rep', 'score', 'false_claims', ...METRIC_COLS, 'session_file'];
  fs.writeFileSync(path.join(outDir, 'metrics.csv'), toCsv(results.filter((r) => r.found), cols));
  const report = buildReport(results, { baseline, threshold });
  fs.writeFileSync(path.join(outDir, 'report.md'), report);
  process.stdout.write(report + '\n');
  process.stderr.write(`wrote ${path.join(outDir, 'metrics.csv')} and ${path.join(outDir, 'report.md')}\n`);
}

function main() {
  const args = parseArgs(process.argv.slice(2));
  const cmd = args._[0];
  if (cmd === 'init') return cmdInit(args);
  if (cmd === 'parse') return cmdParse(args);
  process.stdout.write(
    'usage:\n' +
      '  node parse-sessions.js init  --tasks tasks.json [--conditions A,B,C,D] [--reps 2] [--out runs.csv] [--seed 42] [--force]\n' +
      '  node parse-sessions.js parse --tasks tasks.json --runs runs.csv [--projects ~/.claude/projects] [--baseline B] [--threshold 0.15] [--out dir]\n'
  );
  process.exit(cmd ? 1 : 0);
}

if (require.main === module) main();

module.exports = { analyze, parseCsv, buildReport };

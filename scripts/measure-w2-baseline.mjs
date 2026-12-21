#!/usr/bin/env node
// PromptKit OS W2.1a Offline Real-World Baseline Measurement Engine
//
// One implementation behind scripts/measure-w2-baseline.sh and
// scripts/measure-w2-baseline.ps1 so Bash and PowerShell cannot drift.
// Offline only: reads Git objects and supplied JSONL files. It does not call a
// network service, a model, or GitHub. No credentials are needed.
//
// Modes:
//   corpus     Task Record corpus bytes, proxy tokens, fields, classification,
//              engineering-effectiveness indicators.
//   lifecycle  PR/commit topology, reconciliation categories, recorded AUTHZ
//              checkpoints, and the reproducible W1.2-W1.5 sample.
//   read-chain Illustrative static L0-L3 and L1/L2 read chains with progressive
//              apertures, tokenizer category (optional), and UNMEASURED observed
//              category.
//   session    Offline analysis of recorded host JSONL telemetry.
//
// Conventions:
//   raw_bytes        bytes of the committed Git blob (corpus totals) or, for
//                    read-chain edges and session reads, the raw blob size the
//                    read was taken from (excerpts slice normalized bytes)
//   normalized_bytes bytes after stripping CR characters (existing repo convention)
//                    For excerpt access this is the actual excerpt normalized
//                    byte count, not the whole blob.
//   proxy_tokens     floor((normalized_bytes + 2) / 4), the repository bytes/4
//                    convention used by measure-tokens.sh
//   aggregate tokens sum per-item proxy_tokens; they are never recomputed from
//                    the aggregate byte total
//   percentiles      median = average of two middle values for even n;
//                    p75/p95 = nearest-rank ceil(p*n)
//   uniqueness       read-chain "unique_bytes" is a content-coverage measure:
//                    for each path it sums the largest read extent (bytes of the
//                    blob, not of distinct line content). Session "unique bytes"
//                    is exact read-unit uniqueness keyed by path+access+start+end.
//   PR attribution   landed merges use first-parent-to-merge (p1..merge) so
//                    unrelated main-side commits after the merge base are never
//                    misattributed to the PR; proposed (unlanded) branch heads
//                    would use merge-base-to-branch-head. W2.1a measures landed
//                    history only.
//
// Strict mode compares published pinned-baseline constants only when --rev is
// the pinned baseline commit. Other revisions run structural checks and never
// freeze naturally growing corpus totals against current main.

import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const DEFAULT_REPO = path.resolve(__dirname, '..');
const PINNED_BASELINE = 'c4749502dbe13b672dffc64b52b6b4fd30e34435';
const CONVENTION = 'floor((normalized_bytes+2)/4)';

const REQUIRED_LABELS = [
  'Record Type', 'Task ID', 'Specification', 'Owner / Actor', 'Execution Scope',
  'Approval Boundary', 'Created', 'Objective', 'Explicit Non-Goals', 'Dependencies',
  'Risk', 'Verification Condition', 'Mode', 'Batch Authorization', 'Soft Checkpoint',
  'Hard Checkpoint', 'Event-Driven Checkpoints', 'Stop Conditions', 'Host Timer Capability',
  'Execution State', 'Mapped `pk:tasks` Status', 'Active Task Pointer', 'Start Time',
  'Current Actor', 'Next Action', 'Changed Files', 'Scope Change Records',
  'Checkpoint Records', 'Handoff Records', 'Verification Evidence', 'CI Evidence',
  'Review Evidence', 'Commit Evidence', 'Pull Request Evidence', 'Release Evidence',
  'Blocker and Resume Condition', 'Completion State', 'Acceptance Results',
  'Changed-File Summary', 'Completion Exception', 'Completion Decision and Timestamp',
];

const FIELD_CATEGORIES = new Map();
for (const label of ['Record Type', 'Record Form', 'Task ID', 'Ceremony Level', 'PromptKit Adaptation Profile', 'Work Type', 'Planning Record Link', 'Planning Depth Reference', 'Assumption Record Links', 'Specification', 'External Reference (Optional)', 'Owner / Actor', 'Execution Scope', 'Approval Boundary', 'Created']) FIELD_CATEGORIES.set(label, 'identity');
for (const label of ['Objective', 'In Scope', 'Explicit Non-Goals', 'Dependencies', 'Risk', 'Verification Condition']) FIELD_CATEGORIES.set(label, 'boundaries');
for (const label of ['Mode', 'TDD Enforcement Mode', 'Batch Authorization', 'Authorization Checkpoint Reference', 'Soft Checkpoint', 'Hard Checkpoint', 'Event-Driven Checkpoints', 'Stop Conditions', 'Host Timer Capability']) FIELD_CATEGORIES.set(label, 'policy');
for (const label of ['Execution State', 'Mapped `pk:tasks` Status', 'Active Task Pointer', 'Start Time', 'Current Actor', 'Next Action']) FIELD_CATEGORIES.set(label, 'state');
for (const label of ['Changed Files', 'Scope Change Records', 'Checkpoint Records', 'Handoff Records', 'Verification Evidence', 'Behavior IDs [Required when enabled]', 'TDD Intent Register [Required when enabled]', 'TDD Execution Evidence [Required when enabled]', 'TDD Exception Verification [Required for Documentation, Configuration, or Research Work; Not applicable for Code Work]', 'CI Evidence', 'Review Evidence', 'Commit Evidence', 'Commit Evidence Entry', 'Pull Request Evidence', 'Release Evidence', 'Blocker and Resume Condition', 'Completion State', 'Acceptance Results', 'Changed-File Summary', 'Completion Exception', 'Completion Decision and Timestamp']) FIELD_CATEGORIES.set(label, 'evidence');

// Updated from the pinned c474950 run. Only checked when --rev resolves to the
// pinned baseline; current main corpus totals are never frozen.
const PINNED_EXPECTED = {
  corpus: {
    task_records: 133,
    scope_change_records: 7,
    raw_bytes: 1843860,
    normalized_bytes: 1843860,
    proxy_tokens: 460978,
    required_slots: 5453,
    substantive_required_slots: 4621,
    policy_null_slots: 830,
    l2_samples: 57,
    l3_samples: 7,
    l2_lite_samples: 40,
    l3_full_samples: 7,
    current_schema_samples: 48,
    historical_schema_samples: 85,
    completed_samples: 62,
    incomplete_samples: 71,
    scope_raw_bytes: 32412,
    scope_proxy_tokens: 8103,
  },
  lifecycle: {
    w1_prs: 8,
    w1_commits: 13,
    w1_initial_creation: 4,
    w1_bundled_updates: 4,
    w1_dedicated_updates: 5,
    w1_dedicated_prs: 4,
    w1_implementation_prs: 4,
    w1_unrelated_record_edits: 0,
    w1_ambiguous_associations: 0,
    w1_recorded_authz: 13,
  },
  readChain: {
    'L0-direct_balanced_minimal_cumulative_bytes': 9611,
    'L1-fix_balanced_minimal_cumulative_bytes': 33601,
    'L1-fix_balanced_default_cumulative_bytes': 79270,
    'L1-fix_balanced_extended_unique_bytes': 127606,
    'L1-fix_lite_minimal_cumulative_bytes': 29770,
    'L2-pr_balanced_minimal_cumulative_bytes': 36176,
    'L2-pr_balanced_default_cumulative_bytes': 64041,
    'L2-pr_balanced_extended_cumulative_bytes': 132812,
    'L2-pr_balanced_extended_unique_bytes': 129016,
    'L2-pr_lite_default_cumulative_bytes': 60210,
    'L3-release_balanced_minimal_cumulative_bytes': 63231,
    'L3-release_balanced_default_cumulative_bytes': 86217,
    'L3-release_balanced_extended_unique_bytes': 140398,
  },
};

class CliError extends Error {
  constructor(code, message) {
    super(message);
    this.code = code;
  }
}

function fail(code, message) {
  process.stderr.write(`W2_ERROR|${code}|${message}\n`);
  process.exit(2);
}

function emit(line) {
  process.stdout.write(`${line}\n`);
}

function usage() {
  emit('Usage: measure-w2-baseline <corpus|lifecycle|read-chain|session> [options]');
  emit('Global options: --repo <path>  --rev <sha>  --strict');
  emit('corpus:    [--repo <path>] [--rev <sha>] [--strict]');
  emit('lifecycle: [--repo <path>] [--rev <sha>] [--strict]');
  emit('read-chain:[--repo <path>] [--rev <sha>] [--profile balanced|lite|both] [--tokenizer auto|off] [--strict]');
  emit('session:   --session <file> | --session-dir <dir> [--label <name>]');
}

function parseArgs(argv) {
  const opts = { mode: '', repo: DEFAULT_REPO, rev: 'HEAD', strict: false, profile: 'both', tokenizer: 'auto', session: '', sessionDir: '', label: '' };
  if (argv.length === 0 || argv[0] === '-h' || argv[0] === '--help') {
    usage();
    process.exit(0);
  }
  opts.mode = argv[0];
  if (!['corpus', 'lifecycle', 'read-chain', 'session'].includes(opts.mode)) throw new CliError('BAD_MODE', `unknown mode: ${opts.mode}`);
  for (let i = 1; i < argv.length; i++) {
    const a = argv[i];
    const next = () => {
      if (i + 1 >= argv.length) throw new CliError('BAD_ARGS', `missing value for ${a}`);
      return argv[++i];
    };
    if (a === '--strict') opts.strict = true;
    else if (a === '--repo') opts.repo = path.resolve(next());
    else if (a === '--rev') opts.rev = next();
    else if (a === '--profile') opts.profile = next();
    else if (a === '--tokenizer') opts.tokenizer = next();
    else if (a === '--session') opts.session = next();
    else if (a === '--session-dir') opts.sessionDir = next();
    else if (a === '--label') opts.label = next();
    else if (a === '-h' || a === '--help') { usage(); process.exit(0); }
    else throw new CliError('BAD_ARGS', `unknown argument: ${a}`);
  }
  if (!['both', 'balanced', 'lite'].includes(opts.profile)) throw new CliError('BAD_ARGS', `bad profile: ${opts.profile}`);
  if (!['auto', 'off'].includes(opts.tokenizer)) throw new CliError('BAD_ARGS', `bad tokenizer mode: ${opts.tokenizer}`);
  return opts;
}

function runGit(repo, args, { buffer = false, input, allowFail = false } = {}) {
  const res = spawnSync('git', ['-C', repo, ...args], {
    input,
    encoding: buffer ? undefined : 'utf8',
    maxBuffer: 128 * 1024 * 1024,
  });
  if (res.error) throw new CliError('GIT_UNAVAILABLE', res.error.message);
  if (res.status !== 0 && !allowFail) {
    const err = res.stderr ? res.stderr.toString().trim() : '';
    throw new CliError('GIT_FAILED', `${args.join(' ')}: ${err}`);
  }
  return res;
}

function resolveRev(repo, rev) {
  const res = runGit(repo, ['rev-parse', '--verify', `${rev}^{commit}`], { allowFail: true });
  if (res.status !== 0) throw new CliError('BAD_REV', `cannot resolve revision: ${rev}`);
  const sha = res.stdout.trim();
  if (!/^[0-9a-f]{40}$/.test(sha)) throw new CliError('BAD_REV', `not a commit SHA: ${rev}`);
  return sha;
}

function listFiles(repo, rev, pathspec) {
  const res = runGit(repo, ['ls-tree', '-r', '-z', '--name-only', rev, '--', pathspec], { buffer: true });
  return res.stdout.toString('utf8').split('\0').filter(Boolean).sort();
}

function readBlob(repo, rev, filePath, cache = null) {
  const key = `${rev}:${filePath}`;
  if (cache && cache.has(key)) return cache.get(key);
  const exists = runGit(repo, ['cat-file', '-e', key], { allowFail: true });
  let value = null;
  if (exists.status === 0) {
    const res = runGit(repo, ['cat-file', 'blob', key], { buffer: true });
    value = res.stdout;
  }
  if (cache) cache.set(key, value);
  return value;
}

function normalized(buf) {
  return buf.toString('utf8').replace(/\r/g, '');
}

function proxyTokens(normalizedBytes) {
  return Math.floor((normalizedBytes + 2) / 4);
}

function normBytes(buf) {
  return Buffer.byteLength(normalized(buf), 'utf8');
}

function cleanFieldValue(raw) {
  return raw.replace(/<!--[\s\S]*?-->/g, '').trim();
}

function scalarValue(entry) {
  if (!entry) return '';
  let v = entry.value.replace(/\s+/g, ' ').trim();
  while (v.length >= 2 && v.startsWith('`') && v.endsWith('`')) v = v.slice(1, -1).trim();
  return v;
}

function isPlaceholder(v) {
  if (!v) return false;
  return /^\[[^\]]+\]$/.test(v) || /^<[^>]+>$/.test(v);
}

// Fields whose values may legitimately be a null token. Boundary fields
// (Objective, In Scope, Explicit Non-Goals, Dependencies, Risk, Verification
// Condition) never classify as policy_null: a "None" there is a recorded
// decision, and a negative statement ("No live work.", "No production
// deployment is authorized.") is a substantive non-goal, not an absent value.
const NULLABLE_LABELS = new Set([
  'Record Type', 'Task ID', 'Specification', 'Owner / Actor', 'Execution Scope',
  'Approval Boundary', 'Created', 'Mode', 'Batch Authorization',
  'Authorization Checkpoint Reference', 'Soft Checkpoint', 'Hard Checkpoint',
  'Event-Driven Checkpoints', 'Stop Conditions', 'Host Timer Capability',
  'Execution State', 'Mapped `pk:tasks` Status', 'Active Task Pointer', 'Start Time',
  'Current Actor', 'Next Action', 'Changed Files', 'Scope Change Records',
  'Checkpoint Records', 'Handoff Records', 'Verification Evidence',
  'Behavior IDs [Required when enabled]',
  'TDD Intent Register [Required when enabled]',
  'TDD Execution Evidence [Required when enabled]',
  'TDD Exception Verification [Required for Documentation, Configuration, or Research Work; Not applicable for Code Work]',
  'CI Evidence', 'Review Evidence', 'Commit Evidence', 'Commit Evidence Entry',
  'Pull Request Evidence', 'Release Evidence', 'Blocker and Resume Condition',
  'Completion State', 'Acceptance Results', 'Changed-File Summary',
  'Completion Exception', 'Completion Decision and Timestamp',
]);

// Bounded, field-aware null classification. Only exact null tokens count as
// policy_null. A null token may carry a delimiter and a short continuation
// (at most 6 words, e.g. "N/A - policy-null"), but any longer or sentence-
// shaped continuation ("None. Issue #789 is the only external input; ...") is
// substantive content. Values that merely start with a null-like prefix
// ("No live work.", "No production deployment is authorized.") are always
// substantive: they assert something.
const NULL_TOKEN = '(?:n/?a|none|not applicable|disabled|unanswered|not measured|not tracked|not required)';
const NULL_EXACT = new RegExp(`^${NULL_TOKEN}$`);
const NULL_CONTINUATION = new RegExp(`^${NULL_TOKEN}[\\s]+[-:—–,;]?\\s+(?:\\S+\\s+){0,5}\\S+[\\s]*[.;:—–-]?$`);

function isPolicyNull(label, v) {
  if (!v) return false;
  if (!NULLABLE_LABELS.has(label)) return false;
  const s = v.toLowerCase().replace(/\s+/g, ' ').trim();
  if (NULL_EXACT.test(s)) return true;
  if (NULL_CONTINUATION.test(s)) return true;
  return false;
}

function fieldStatus(label, entry) {
  if (!entry) return 'missing';
  if (!entry.value) return 'empty';
  const s = scalarValue(entry);
  if (!s) return 'empty';
  if (isPlaceholder(s)) return 'placeholder';
  if (isPolicyNull(label, s)) return 'policy_null';
  return 'substantive';
}

function parseFields(text) {
  const lines = text.replace(/\r/g, '').split('\n');
  const fields = new Map();
  for (let i = 0; i < lines.length; i++) {
    const m = lines[i].match(/^- \*\*(.+?)\*\*(?:\s*\*\([^\n]*?\)\*)?\s*:\s*(.*)$/);
    if (!m) continue;
    const label = m[1].replace(/\s+/g, ' ').trim();
    let raw = m[2];
    let j = i + 1;
    while (j < lines.length) {
      const line = lines[j];
      if (line.trim() === '') {
        if (j + 1 < lines.length && /^( {2,}|\t)/.test(lines[j + 1])) {
          raw += '\n';
          j++;
          continue;
        }
        break;
      }
      if (/^( {2,}|\t)/.test(line)) {
        raw += `\n${line}`;
        j++;
        continue;
      }
      break;
    }
    const value = cleanFieldValue(raw);
    const entry = { label, raw: m[2], value };
    if (!fields.has(label)) fields.set(label, []);
    fields.get(label).push(entry);
  }
  return fields;
}

function firstEntry(fields, label) {
  const arr = fields.get(label);
  return arr && arr.length ? arr[0] : null;
}

function fieldScalar(fields, label) {
  return scalarValue(firstEntry(fields, label));
}

function classifyLevel(v) {
  const s = v.toLowerCase();
  if (/level\s*3\b|release[- ]critical/.test(s)) return 'L3';
  if (/level\s*2\b|controlled/.test(s)) return 'L2';
  if (/level\s*1\b|standard/.test(s)) return 'L1';
  if (/level\s*0\b|direct/.test(s)) return 'L0';
  return 'unspecified';
}

function classifyForm(v) {
  const s = v.toLowerCase().trim();
  if (s === 'lite') return 'Lite';
  if (s === 'full') return 'Full';
  return 'unspecified';
}

function classifyCompletion(v) {
  const s = v.toLowerCase().trim();
  return s.startsWith('completed') ? 'completed' : 'incomplete';
}

function parseRecord(filePath, buf) {
  const rawBytes = buf.length;
  const text = normalized(buf);
  const normalizedBytes = Buffer.byteLength(text, 'utf8');
  const lines = text.split('\n').length - 1;
  const fields = parseFields(text);
  const level = classifyLevel(fieldScalar(fields, 'Ceremony Level'));
  const form = classifyForm(fieldScalar(fields, 'Record Form'));
  const schema = firstEntry(fields, 'Record Form') ? 'current' : 'historical';
  const completion = classifyCompletion(fieldScalar(fields, 'Completion State'));
  const statuses = {};
  for (const label of REQUIRED_LABELS) statuses[label] = fieldStatus(label, firstEntry(fields, label));
  const meaningfulRequired = REQUIRED_LABELS.filter((l) => statuses[l] === 'substantive').length;
  return {
    path: filePath,
    rawBytes,
    normalizedBytes,
    proxyTokens: proxyTokens(normalizedBytes),
    lines,
    text,
    fields,
    level,
    form,
    schema,
    completion,
    statuses,
    meaningfulRequired,
    taskId: fieldScalar(fields, 'Task ID') || path.basename(filePath, '.md'),
  };
}

function authzIdsFromText(text) {
  const ids = new Set();
  for (const m of text.matchAll(/<a id="(AUTHZ-[^"]+)"><\/a>/g)) ids.add(m[1]);
  for (const m of text.matchAll(/^### (AUTHZ-[^\s]+)/gm)) ids.add(m[1]);
  return [...ids].sort();
}

// Canonical Task Record detection: exactly docs/tasks/TASK-YYYY-MM-DD-slug.md
// at the repository root, never auxiliary .scope-/.checkpoint-/.handoff-
// records and never TASK-*.md files inside synthetic fixtures, nested example
// repositories, or any other directory. This keeps W2.1a's own fixtures (and
// every other test fixture) out of future lifecycle and corpus measurements.
const CANONICAL_TASK_RECORD = /^docs\/tasks\/TASK-\d{4}-\d{2}-\d{2}-[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.md$/;

function isTaskRecordPath(p) {
  const s = p.replace(/\\/g, '/');
  if (!CANONICAL_TASK_RECORD.test(s)) return false;
  // Auxiliary suffixes are never regular Task Records even if the name shape
  // could match (e.g. TASK-2026-01-01-alpha.scope-1.md, .checkpoint-1.md,
  // .handoff-1.md).
  return !/\.(?:scope|checkpoint|handoff)-\d+\.md$/.test(s);
}

function isScopeChangePath(p) {
  return /^docs\/tasks\/TASK-.*\.scope-\d+\.md$/.test(p.replace(/\\/g, '/'));
}

function loadCorpus(repo, rev, blobCache = new Map()) {
  const files = listFiles(repo, rev, 'docs/tasks');
  const records = [];
  const scopes = [];
  for (const f of files) {
    if (isTaskRecordPath(f)) {
      const buf = readBlob(repo, rev, f, blobCache);
      if (!buf) throw new CliError('MISSING_BLOB', `cannot read ${rev}:${f}`);
      records.push(parseRecord(f, buf));
    } else if (isScopeChangePath(f)) {
      const buf = readBlob(repo, rev, f, blobCache);
      if (!buf) throw new CliError('MISSING_BLOB', `cannot read ${rev}:${f}`);
      const nb = normBytes(buf);
      const scopeText = normalized(buf);
      scopes.push({ path: f, rawBytes: buf.length, normalizedBytes: nb, proxyTokens: proxyTokens(nb), lines: scopeText.split('\n').length - 1 });
    }
  }
  records.sort((a, b) => a.path.localeCompare(b.path));
  scopes.sort((a, b) => a.path.localeCompare(b.path));
  return { records, scopes };
}

function medianSorted(sorted) {
  const n = sorted.length;
  if (!n) return 0;
  if (n % 2 === 1) return sorted[(n - 1) / 2];
  return (sorted[n / 2 - 1] + sorted[n / 2]) / 2;
}

function percentileSorted(sorted, p) {
  if (!sorted.length) return 0;
  const idx = Math.min(sorted.length - 1, Math.max(0, Math.ceil(p * sorted.length) - 1));
  return sorted[idx];
}

function fmtNum(v) {
  if (typeof v !== 'number' || Number.isNaN(v)) return String(v);
  return Number.isInteger(v) ? String(v) : v.toFixed(1);
}

function emitStats(group, metric, values) {
  if (!values.length) return;
  const sorted = [...values].sort((a, b) => a - b);
  const total = values.reduce((a, b) => a + b, 0);
  emit(`CORPUS_STAT|group=${group}|metric=${metric}|n=${values.length}|median=${fmtNum(medianSorted(sorted))}|p75=${fmtNum(percentileSorted(sorted, 0.75))}|p95=${fmtNum(percentileSorted(sorted, 0.95))}|max=${fmtNum(sorted[sorted.length - 1])}|total=${fmtNum(total)}`);
}

function strictCompare(scope, opts, rev, checks) {
  if (!opts.strict) return;
  if (rev !== PINNED_BASELINE) {
    emit(`STRICT|scope=${scope}|status=PASS|mode=structural|rev=${rev}|note=pinned baseline totals are compared only at ${PINNED_BASELINE}; growing current-main totals are not frozen`);
    return;
  }
  const expected = PINNED_EXPECTED[scope] || {};
  let failed = 0;
  let checked = 0;
  for (const [key, want] of Object.entries(expected)) {
    const got = checks[key];
    checked++;
    if (got === undefined) {
      emit(`BASELINE_CHECK|scope=${scope}|key=${key}|measured=missing|expected=${want}|FAIL`);
      failed++;
      continue;
    }
    const ok = String(got) === String(want);
    emit(`BASELINE_CHECK|scope=${scope}|key=${key}|measured=${got}|expected=${want}|${ok ? 'PASS' : 'FAIL'}`);
    if (!ok) failed++;
  }
  if (checked === 0) {
    emit(`BASELINE_CHECK|scope=${scope}|status=UNMEASURED|reason=no-pinned-constants-registered`);
    return;
  }
  emit(`STRICT|scope=${scope}|status=${failed === 0 ? 'PASS' : 'FAIL'}|mode=pinned|rev=${rev}|checks=${checked}|failed=${failed}`);
  if (failed > 0) process.exit(1);
}

function runCorpus(opts) {
  const rev = resolveRev(opts.repo, opts.rev);
  const blobCache = new Map();
  const { records, scopes } = loadCorpus(opts.repo, rev, blobCache);

  emit(`PROVENANCE|tool=measure-w2-baseline|mode=corpus|rev=${rev}|raw_bytes=git-blob|normalized_bytes=cr-stripped|convention=${CONVENTION}|percentiles=median-avg-p75-p95-nearest-rank`);
  emit(`CORPUS_TOTAL|task_records=${records.length}|scope_change_records=${scopes.length}|raw_bytes=${records.reduce((a, r) => a + r.rawBytes, 0)}|normalized_bytes=${records.reduce((a, r) => a + r.normalizedBytes, 0)}|proxy_tokens=${records.reduce((a, r) => a + r.proxyTokens, 0)}|lines=${records.reduce((a, r) => a + r.lines, 0)}|scope_raw_bytes=${scopes.reduce((a, s) => a + s.rawBytes, 0)}|scope_normalized_bytes=${scopes.reduce((a, s) => a + s.normalizedBytes, 0)}|scope_proxy_tokens=${scopes.reduce((a, s) => a + s.proxyTokens, 0)}`);

  const groups = new Map();
  groups.set('all_records', records);
  for (const level of ['L0', 'L1', 'L2', 'L3', 'unspecified']) {
    const g = records.filter((r) => r.level === level);
    if (g.length) groups.set(`level=${level}`, g);
  }
  for (const form of ['Lite', 'Full', 'unspecified']) {
    const g = records.filter((r) => r.form === form);
    if (g.length) groups.set(`form=${form}`, g);
  }
  for (const schema of ['current', 'historical']) {
    const g = records.filter((r) => r.schema === schema);
    if (g.length) groups.set(`schema=${schema}`, g);
  }
  for (const completion of ['completed', 'incomplete']) {
    const g = records.filter((r) => r.completion === completion);
    if (g.length) groups.set(`completion=${completion}`, g);
  }
  for (const level of ['L1', 'L2', 'L3', 'unspecified']) {
    for (const form of ['Lite', 'Full', 'unspecified']) {
      const g = records.filter((r) => r.level === level && r.form === form);
      if (g.length) groups.set(`level=${level}|form=${form}`, g);
    }
  }
  for (const schema of ['current', 'historical']) {
    for (const completion of ['completed', 'incomplete']) {
      const g = records.filter((r) => r.schema === schema && r.completion === completion);
      if (g.length) groups.set(`schema=${schema}|completion=${completion}`, g);
    }
  }
  for (const [group, g] of groups) {
    emitStats(group, 'raw_bytes', g.map((r) => r.rawBytes));
    emitStats(group, 'normalized_bytes', g.map((r) => r.normalizedBytes));
    emitStats(group, 'proxy_tokens', g.map((r) => r.proxyTokens));
    emitStats(group, 'lines', g.map((r) => r.lines));
    emitStats(group, 'meaningful_required_fields', g.map((r) => r.meaningfulRequired));
  }
  if (scopes.length) {
    emitStats('scope_change', 'raw_bytes', scopes.map((s) => s.rawBytes));
    emitStats('scope_change', 'normalized_bytes', scopes.map((s) => s.normalizedBytes));
    emitStats('scope_change', 'proxy_tokens', scopes.map((s) => s.proxyTokens));
    emitStats('scope_change', 'lines', scopes.map((s) => s.lines));
  }

  const cross = new Map();
  for (const r of records) {
    const key = `level=${r.level}|form=${r.form}|schema=${r.schema}|completion=${r.completion}`;
    if (!cross.has(key)) cross.set(key, { n: 0, tokens: 0, bytes: 0, meaningful: 0 });
    const c = cross.get(key);
    c.n++;
    c.tokens += r.proxyTokens;
    c.bytes += r.normalizedBytes;
    c.meaningful += r.meaningfulRequired;
  }
  for (const key of [...cross.keys()].sort()) {
    const c = cross.get(key);
    emit(`CORPUS_CROSSTAB|${key}|n=${c.n}|normalized_bytes_total=${c.bytes}|proxy_tokens_total=${c.tokens}|meaningful_required_fields_total=${c.meaningful}`);
  }

  const allRequired = new Set(REQUIRED_LABELS);
  const optionalLabels = new Set();
  for (const r of records) for (const label of r.fields.keys()) if (!allRequired.has(label)) optionalLabels.add(label);

  const fieldCounts = new Map();
  for (const label of [...REQUIRED_LABELS, ...[...optionalLabels].sort()]) {
    fieldCounts.set(label, { label, required: allRequired.has(label), category: FIELD_CATEGORIES.get(label) || 'other', present: 0, substantive: 0, policy_null: 0, placeholder: 0, empty: 0, missing: 0 });
  }
  for (const r of records) {
    for (const [label, c] of fieldCounts) {
      if (allRequired.has(label)) {
        const s = r.statuses[label];
        if (s === 'missing') c.missing++;
        else {
          c.present++;
          c[s]++;
        }
      } else {
        const entry = firstEntry(r.fields, label);
        if (entry) {
          c.present++;
          c[fieldStatus(label, entry)]++;
        } else {
          c.missing++;
        }
      }
    }
  }
  for (const c of fieldCounts.values()) {
    emit(`FIELD|label=${c.label}|category=${c.category}|required=${c.required ? 'yes' : 'no'}|present=${c.present}|substantive=${c.substantive}|policy_null=${c.policy_null}|placeholder=${c.placeholder}|empty=${c.empty}|missing=${c.missing}`);
  }
  const reqTotals = { present: 0, substantive: 0, policy_null: 0, placeholder: 0, empty: 0, missing: 0 };
  for (const c of fieldCounts.values()) if (c.required) for (const k of Object.keys(reqTotals)) reqTotals[k] += c[k];
  const optTotals = { slots: records.length * optionalLabels.size, present: 0, substantive: 0, policy_null: 0, placeholder: 0, empty: 0, missing: 0 };
  for (const c of fieldCounts.values()) if (!c.required) {
    optTotals.present += c.present;
    optTotals.substantive += c.substantive;
    optTotals.policy_null += c.policy_null;
    optTotals.placeholder += c.placeholder;
    optTotals.empty += c.empty;
    optTotals.missing += c.missing;
  }
  emit(`FIELD_SUMMARY|records=${records.length}|required_labels=${REQUIRED_LABELS.length}|required_slots=${records.length * REQUIRED_LABELS.length}|present=${reqTotals.present}|substantive=${reqTotals.substantive}|policy_null=${reqTotals.policy_null}|placeholder=${reqTotals.placeholder}|empty=${reqTotals.empty}|missing=${reqTotals.missing}|optional_labels_observed=${optionalLabels.size}|optional_slots=${optTotals.slots}|optional_present=${optTotals.present}|optional_substantive=${optTotals.substantive}|optional_policy_null=${optTotals.policy_null}|optional_placeholder=${optTotals.placeholder}|optional_empty=${optTotals.empty}|optional_missing=${optTotals.missing}|interpretation=policy-null-and-repeated-content-are-not-waste`);

  const catTotals = new Map();
  for (const c of fieldCounts.values()) {
    if (!catTotals.has(c.category)) catTotals.set(c.category, { labels: 0, present: 0, substantive: 0, policy_null: 0, placeholder: 0, empty: 0, missing: 0 });
    const t = catTotals.get(c.category);
    t.labels++;
    for (const k of ['present', 'substantive', 'policy_null', 'placeholder', 'empty', 'missing']) t[k] += c[k];
  }
  for (const [cat, t] of [...catTotals.entries()].sort()) {
    emit(`FIELD_CATEGORY|category=${cat}|labels=${t.labels}|present=${t.present}|substantive=${t.substantive}|policy_null=${t.policy_null}|placeholder=${t.placeholder}|empty=${t.empty}|missing=${t.missing}`);
  }

  const lineCounts = new Map();
  for (const r of records) {
    const seen = new Map();
    for (const line of r.text.split('\n')) {
      const l = line.trimEnd();
      if (!l.trim()) continue;
      seen.set(l, (seen.get(l) || 0) + 1);
    }
    for (const [l, c] of seen) lineCounts.set(l, (lineCounts.get(l) || 0) + c);
  }
  let extraOccurrences = 0;
  let extraBytes = 0;
  let nonemptyTotal = 0;
  for (const [l, c] of lineCounts) {
    nonemptyTotal += c;
    if (c > 1) {
      extraOccurrences += c - 1;
      extraBytes += (c - 1) * Buffer.byteLength(`${l}\n`, 'utf8');
    }
  }
  emit(`CORPUS_CONTENT|distinct_nonempty_lines=${lineCounts.size}|nonempty_line_occurrences=${nonemptyTotal}|repeated_line_extra_occurrences=${extraOccurrences}|repeated_line_extra_bytes=${extraBytes}|interpretation=neutral-not-waste`);

  const evidenceLabels = ['Verification Evidence', 'CI Evidence', 'Review Evidence', 'Commit Evidence', 'Pull Request Evidence', 'Release Evidence'];
  const evidenceSubstantive = Object.fromEntries(evidenceLabels.map((l) => [l, 0]));
  let recordsAllEvidence = 0;
  let acTotal = 0;
  let acChecked = 0;
  let recordsWithMarker = 0;
  let recordsWithPassMarker = 0;
  let recordsWithFailMarker = 0;
  let specSubstantive = 0;
  let localSpecLinks = 0;
  let localSpecResolved = 0;
  let externalTrace = 0;
  let taskAnchors = 0;
  let blockerSubstantive = 0;
  let scopeRefSubstantive = 0;
  let checkpointRefSubstantive = 0;
  let handoffRefSubstantive = 0;
  let inScopeSubstantive = 0;
  let nonGoalsSubstantive = 0;
  let changedFilesSubstantive = 0;
  let recordsWithAuthz = 0;
  let authzCheckpoints = 0;
  const authzIds = new Set();
  let scopeLinks = 0;
  let scopeLinksResolved = 0;

  for (const r of records) {
    const evHit = evidenceLabels.filter((l) => fieldStatus(l, firstEntry(r.fields, l)) === 'substantive');
    for (const l of evHit) evidenceSubstantive[l]++;
    if (evHit.length === evidenceLabels.length) recordsAllEvidence++;
    const acMatches = r.text.match(/^\s*- \[[ xX]\] \*\*AC-/gm) || [];
    acTotal += acMatches.length;
    acChecked += (r.text.match(/^\s*- \[[xX]\] \*\*AC-/gm) || []).length;
    const evText = ['Verification Evidence', 'CI Evidence', 'Acceptance Results', 'Completion Decision and Timestamp']
      .map((l) => (firstEntry(r.fields, l) ? firstEntry(r.fields, l).value : '')).join(' ');
    if (/exit\s+code\s+[0-9]+|exit\s+[0-9]+\b|\bpass(?:ed)?\b|\bsuccess(?:ful)?\b|\bfail(?:ed|ure)?\b|\bblocked\b|not measured/i.test(evText)) recordsWithMarker++;
    if (/\bpass(?:ed)?\b|\bsuccess(?:ful)?\b|exit\s+(?:code\s+)?0\b/i.test(evText)) recordsWithPassMarker++;
    if (/\bfail(?:ed|ure)?\b|exit\s+(?:code\s+)?[1-9]\b/i.test(evText)) recordsWithFailMarker++;
    const spec = fieldScalar(r.fields, 'Specification');
    if (fieldStatus('Specification', firstEntry(r.fields, 'Specification')) === 'substantive') specSubstantive++;
    for (const m of spec.matchAll(/docs\/[A-Za-z0-9._\/-]+\.md/g)) {
      localSpecLinks++;
      if (readBlob(opts.repo, rev, m[0], blobCache)) localSpecResolved++;
    }
    const extRef = `${spec} ${fieldScalar(r.fields, 'External Reference (Optional)')}`;
    if (/https?:\/\/|#\d+|issues\/\d+/.test(extRef)) externalTrace++;
    if (r.taskId && r.text.includes(`<a id="${r.taskId}"></a>`)) taskAnchors++;
    if (fieldStatus('Blocker and Resume Condition', firstEntry(r.fields, 'Blocker and Resume Condition')) === 'substantive') blockerSubstantive++;
    if (fieldStatus('Scope Change Records', firstEntry(r.fields, 'Scope Change Records')) === 'substantive') scopeRefSubstantive++;
    if (fieldStatus('Checkpoint Records', firstEntry(r.fields, 'Checkpoint Records')) === 'substantive') checkpointRefSubstantive++;
    if (fieldStatus('Handoff Records', firstEntry(r.fields, 'Handoff Records')) === 'substantive') handoffRefSubstantive++;
    if (fieldStatus('In Scope', firstEntry(r.fields, 'In Scope')) === 'substantive') inScopeSubstantive++;
    if (fieldStatus('Explicit Non-Goals', firstEntry(r.fields, 'Explicit Non-Goals')) === 'substantive') nonGoalsSubstantive++;
    if (fieldStatus('Changed Files', firstEntry(r.fields, 'Changed Files')) === 'substantive') changedFilesSubstantive++;
    const ids = authzIdsFromText(r.text);
    if (ids.length) recordsWithAuthz++;
    authzCheckpoints += ids.length;
    for (const id of ids) authzIds.add(id);
    const scopeField = firstEntry(r.fields, 'Scope Change Records');
    if (scopeField) {
      for (const m of scopeField.value.matchAll(/docs\/tasks\/[A-Za-z0-9._\/-]+\.md/g)) {
        scopeLinks++;
        if (readBlob(opts.repo, rev, m[0], blobCache)) scopeLinksResolved++;
      }
    }
  }
  emit(`ENGINEERING|evidence_fields=${evidenceLabels.length}|records_with_all_evidence_fields=${recordsAllEvidence}|${evidenceLabels.map((l) => `substantive_${l.toLowerCase().replace(/[^a-z0-9]+/g, '_')}=${evidenceSubstantive[l]}`).join('|')}|acceptance_criteria_total=${acTotal}|acceptance_criteria_checked=${acChecked}|acceptance_criteria_unchecked=${acTotal - acChecked}|records_with_verification_outcome_marker=${recordsWithMarker}|records_with_pass_marker=${recordsWithPassMarker}|records_with_fail_marker=${recordsWithFailMarker}|records_with_specification_substantive=${specSubstantive}|local_spec_links_recorded=${localSpecLinks}|local_spec_links_resolved=${localSpecResolved}|records_with_external_traceability=${externalTrace}|records_with_task_anchor=${taskAnchors}|records_with_blocker_resume_substantive=${blockerSubstantive}|records_with_scope_change_reference_substantive=${scopeRefSubstantive}|records_with_checkpoint_reference_substantive=${checkpointRefSubstantive}|records_with_handoff_reference_substantive=${handoffRefSubstantive}|records_with_in_scope_substantive=${inScopeSubstantive}|records_with_explicit_non_goals_substantive=${nonGoalsSubstantive}|records_with_changed_files_substantive=${changedFilesSubstantive}|records_with_recorded_authz=${recordsWithAuthz}|recorded_authz_checkpoints=${authzCheckpoints}|recorded_authz_unique_ids=${authzIds.size}|scope_change_files=${scopes.length}|scope_change_links_recorded=${scopeLinks}|scope_change_links_resolved=${scopeLinksResolved}|outcome_marker_method=lexical-presence-not-semantic-truth`);
  emit('ENGINEERING_UNMEASURED|metric=time_saved|status=not-measured|reason=W2.1a has no controlled comparison or live telemetry');
  emit('ENGINEERING_UNMEASURED|metric=rework_rate|status=not-measured|reason=no live session outcome data');
  emit('ENGINEERING_UNMEASURED|metric=active_labor|status=not-measured|reason=git timestamps do not record active labor');
  emit('ENGINEERING_UNMEASURED|metric=first_session_dropoff|status=not-measured|reason=no live multi-session observation in W2.1a');
  emit('ENGINEERING_UNMEASURED|metric=semantic_scope_compliance|status=not-measured|reason=recorded In Scope and Changed Files are presence indicators, not semantic compliance proof');
  emit('ENGINEERING_UNMEASURED|metric=live_token_cost|status=not-measured|reason=no paid or live model session in W2.1a');
  emit('ENGINEERING_UNMEASURED|metric=actual_human_messages|status=not-measured|reason=Git history and Task Records do not contain the human transcript message list');
  emit('ENGINEERING_UNMEASURED|metric=approval_interruptions|status=not-measured|reason=recorded AUTHZ checkpoints are not a count of interruptions');

  strictCompare('corpus', opts, rev, {
    task_records: records.length,
    scope_change_records: scopes.length,
    raw_bytes: records.reduce((a, r) => a + r.rawBytes, 0),
    normalized_bytes: records.reduce((a, r) => a + r.normalizedBytes, 0),
    proxy_tokens: records.reduce((a, r) => a + r.proxyTokens, 0),
    required_slots: records.length * REQUIRED_LABELS.length,
    substantive_required_slots: reqTotals.substantive,
    policy_null_slots: reqTotals.policy_null,
    l2_samples: records.filter((r) => r.level === 'L2').length,
    l3_samples: records.filter((r) => r.level === 'L3').length,
    l2_lite_samples: records.filter((r) => r.level === 'L2' && r.form === 'Lite').length,
    l3_full_samples: records.filter((r) => r.level === 'L3' && r.form === 'Full').length,
    current_schema_samples: records.filter((r) => r.schema === 'current').length,
    historical_schema_samples: records.filter((r) => r.schema === 'historical').length,
    completed_samples: records.filter((r) => r.completion === 'completed').length,
    incomplete_samples: records.filter((r) => r.completion === 'incomplete').length,
    scope_raw_bytes: scopes.reduce((a, s) => a + s.rawBytes, 0),
    scope_proxy_tokens: scopes.reduce((a, s) => a + s.proxyTokens, 0),
  });
}

function parseNameStatus(text) {
  const out = [];
  for (const line of text.split('\n')) {
    if (!line.trim()) continue;
    const parts = line.split('\t');
    if (parts.length < 2) continue;
    const status = parts[0][0];
    const file = parts[parts.length - 1];
    out.push({ status, file });
  }
  return out;
}

// Worktree-safe, target-relative shallow boundary resolution. The shallow
// file must be resolved absolutely against the TARGET repository: a relative
// `--git-path` result (e.g. `.git/shallow`) resolved against the Node process
// working directory reads the wrong repository when measuring from inside the
// target. `--path-format=absolute` is requested first; if that option is
// unsupported the relative result is resolved against the target repo root.
// A known shallow repository whose boundary metadata cannot be read fails
// explicitly; it is never silently treated as complete history.
function shallowBoundaryCommits(repo) {
  const dirRes = runGit(repo, ['rev-parse', '--path-format=absolute', '--git-path', 'shallow'], { allowFail: true });
  let gitPath = '';
  if (dirRes.status === 0) {
    gitPath = dirRes.stdout.trim();
  } else {
    const fallback = runGit(repo, ['rev-parse', '--git-path', 'shallow'], { allowFail: true });
    if (fallback.status !== 0) throw new CliError('SHALLOW_METADATA_UNREADABLE', `cannot resolve shallow file path for ${repo}`);
    gitPath = fallback.stdout.trim();
    if (gitPath && !path.isAbsolute(gitPath)) gitPath = path.resolve(repo, gitPath);
  }
  if (!gitPath) throw new CliError('SHALLOW_METADATA_UNREADABLE', `empty shallow file path for ${repo}`);
  let raw;
  try {
    raw = fs.readFileSync(gitPath, 'utf8');
  } catch {
    throw new CliError('SHALLOW_METADATA_UNREADABLE', `cannot read shallow file ${gitPath} for ${repo}`);
  }
  return raw.split('\n').map((s) => s.trim()).filter((s) => /^[0-9a-f]{40}$/.test(s));
}

// A shallow boundary makes branch history partial only when it actually
// truncates the measured PR branch history: the boundary must be a member of
// the measured p1..p2 history (reachable from p2 but not from p1). A
// boundary outside p1..p2 is shared older or unrelated main-side ancestry and
// says nothing about this PR's branch measurement, even when it is an
// ancestor of the merge or of p1.
function boundaryTruncatesBranch(repo, p1Sha, p2Sha, branchShas) {
  const boundaries = shallowBoundaryCommits(repo);
  if (!boundaries.length) return false;
  const p1SetRes = runGit(repo, ['rev-list', p1Sha], { allowFail: true });
  if (p1SetRes.status !== 0) {
    // p1 history is unreadable: a broken or truncated object database,
    // disclosed rather than guessed.
    return null;
  }
  const p1Set = new Set(p1SetRes.stdout.split('\n').filter(Boolean));
  const p2SetRes = runGit(repo, ['rev-list', p2Sha], { allowFail: true });
  if (p2SetRes.status !== 0) return null;
  const p2Set = new Set(p2SetRes.stdout.split('\n').filter(Boolean));
  const memberSets = [];
  for (const b of boundaries) {
    if (p2Set.has(b) && !p1Set.has(b)) return b;
  }
  // No boundary inside p1..p2. A visible branch commit can still be cut if a
  // boundary is a member of that commit's reachable history but not of p1:
  // the commits above the cut are measurable, the ancestry below it is not.
  for (const s of branchShas) {
    const sRes = runGit(repo, ['rev-list', s], { allowFail: true });
    if (sRes.status !== 0) continue;
    memberSets.push(new Set(sRes.stdout.split('\n').filter(Boolean)));
  }
  for (const b of boundaries) {
    for (const sSet of memberSets) {
      if (sSet.has(b) && !p1Set.has(b)) return b;
    }
  }
  return false;
}

function runLifecycle(opts) {
  const rev = resolveRev(opts.repo, opts.rev);
  const shallow = runGit(opts.repo, ['rev-parse', '--is-shallow-repository']).stdout.trim() === 'true';
  const logRes = runGit(opts.repo, ['log', '--first-parent', '--reverse', '--format=%H%x1f%P%x1f%ct%x1f%s', rev]);
  const fp = [];
  for (const line of logRes.stdout.split('\n')) {
    if (!line.trim()) continue;
    const parts = line.split('\x1f');
    if (parts.length < 4) continue;
    fp.push({ sha: parts[0], parents: parts[1] ? parts[1].split(' ') : [], time: parseInt(parts[2], 10), subject: parts.slice(3).join('\x1f') });
  }
  let boundaryRoots = 0;
  if (shallow) {
    const roots = runGit(opts.repo, ['rev-list', '--max-parents=0', rev], { allowFail: true });
    boundaryRoots = roots.status === 0 ? roots.stdout.split('\n').filter(Boolean).length : 0;
  }
  emit(`HISTORY|shallow=${shallow ? 'true' : 'false'}|first_parent_commits_available=${fp.length}|shallow_boundary_roots=${boundaryRoots}|history_scope=${shallow ? 'available-shallow-history' : 'full-available-history'}|note=${shallow ? 'full repository ancestry is unavailable in this clone; full-history aggregates cover available commits only; boundary roots are shallow cut points, not genuine nested merges' : 'full history available'}`);
  const prs = [];
  const unsupported = { merge_no_pr_subject: 0, merge_octopus: 0, direct_commits_with_record_changes: 0, nested_branch_merges: 0, branch_history_incomplete: 0, branch_commits_unattributable: 0 };
  let totalBranchCommits = 0;

  for (const c of fp) {
    if (c.parents.length >= 2) {
      const pm = c.subject.match(/^Merge pull request #(\d+)\b/);
      if (c.parents.length !== 2 || !pm) {
        if (c.parents.length !== 2) unsupported.merge_octopus++;
        else unsupported.merge_no_pr_subject++;
        emit(`TOPOLOGY|unsupported_merge|sha=${c.sha}|parents=${c.parents.length}|reason=${c.parents.length !== 2 ? 'parent-count-not-2' : 'merge-subject-not-pull-request'}`);
        continue;
      }
      const [p1, p2] = c.parents;
      const num = parseInt(pm[1], 10);
      const branchRes = runGit(opts.repo, ['log', '--reverse', '--format=%H%x1f%ct%x1f%P', `${p1}..${p2}`], { allowFail: true });
      const branchLogOk = branchRes.status === 0;
      const branch = [];
      if (branchLogOk) {
        for (const bl of branchRes.stdout.split('\n')) {
          if (!bl.trim()) continue;
          const bp = bl.split('\x1f');
          if (bp.length < 3) continue;
          branch.push({ sha: bp[0], time: parseInt(bp[1], 10), parents: bp[2] ? bp[2].split(' ') : [] });
        }
      }
      // Landed PR identity and file scope are computed independently of merge
      // base or branch history availability: when both landed trees (p1 and
      // the merge) exist, the first-parent-to-merge diff is always measurable,
      // so a missing or shallow-cut branch history only degrades the
      // per-commit branch measurement, never the PR itself.
      const diffRes = runGit(opts.repo, ['diff', '--no-renames', '--name-status', p1, c.sha], { allowFail: true });
      if (diffRes.status !== 0) {
        emit(`TOPOLOGY|unsupported_merge|sha=${c.sha}|parents=${c.parents.length}|reason=shallow-or-missing-pr-diff`);
        continue;
      }
      const prChanges = parseNameStatus(diffRes.stdout);
      const prFiles = prChanges.map((x) => x.file);
      const touchedRecordFiles = [...new Set(prFiles.filter(isTaskRecordPath))];
      const addedRecordFiles = prChanges.filter((x) => x.status === 'A' && isTaskRecordPath(x.file)).map((x) => x.file);
      const nonRecordFiles = prFiles.filter((f) => !isTaskRecordPath(f));
      // Branch-history availability, disclosed without ever skipping the PR.
      // The merge base does not have to be an ancestor of the earliest visible
      // branch commit: with a synced branch (main merged into the feature
      // branch), the base can sit inside a second-parent chain that
      // `p1..p2` traversal does not surface in order. Only a genuinely
      // missing base or a shallow cut makes the branch measurement partial.
      let branchHistoryState = 'complete';
      if (!branchLogOk) {
        branchHistoryState = 'unavailable';
        unsupported.branch_history_incomplete++;
        emit(`TOPOLOGY|branch_measurement_incomplete|pr=${num}|merge_sha=${c.sha}|reason=shallow-or-missing-branch-history|note=pr-file-scope-remains-complete-first-parent-to-merge-branch-commit-measurement-is-unavailable`);
      } else {
        const baseRes = runGit(opts.repo, ['merge-base', p1, p2], { allowFail: true });
        if (baseRes.status !== 0) {
          branchHistoryState = 'unavailable';
          unsupported.branch_history_incomplete++;
          emit(`TOPOLOGY|branch_measurement_incomplete|pr=${num}|merge_sha=${c.sha}|reason=merge-base-unavailable|note=pr-file-scope-remains-complete-first-parent-to-merge-branch-commit-measurement-is-unavailable`);
        } else {
          const baseSha = baseRes.stdout.trim();
          if (baseSha === p1) {
            // The merge base is the first parent itself. Repository-level
            // shallowness plus baseSha === p1 is NOT sufficient evidence of
            // truncated branch history. A boundary truncates this PR's branch
            // measurement only when it is NOT an ancestor of p1 yet reaches
            // the merge or a branch commit; boundaries inside p1 are shared
            // older ancestry outside p1..p2 and are excluded.
            let state = 'complete';
            if (shallow) {
              const truncator = boundaryTruncatesBranch(opts.repo, p1, p2, branch.map((b) => b.sha));
              if (truncator === null) {
                // Unreadable p1/p2 history: assign the state exactly once.
                state = 'unavailable';
                unsupported.branch_history_incomplete++;
                emit(`TOPOLOGY|branch_measurement_incomplete|pr=${num}|merge_sha=${c.sha}|reason=branch-history-unreadable|note=pr-file-scope-remains-complete-first-parent-to-merge-branch-commit-measurement-is-unavailable`);
              } else if (truncator) {
                state = 'shallow-cut';
                unsupported.branch_history_incomplete++;
                emit(`TOPOLOGY|branch_measurement_incomplete|pr=${num}|merge_sha=${c.sha}|reason=shallow-boundary-truncates-branch-history|boundary=${truncator}|note=pr-file-scope-complete-and-visible-branch-commits-attributed-only-history-below-the-cut-is-partial`);
              }
            }
            branchHistoryState = state;
          } else {
            const baseAncestorOfMerge = runGit(opts.repo, ['merge-base', '--is-ancestor', baseSha, c.sha], { allowFail: true }).status === 0;
            if (!baseAncestorOfMerge) {
              branchHistoryState = 'unavailable';
              unsupported.branch_history_incomplete++;
              emit(`TOPOLOGY|branch_measurement_incomplete|pr=${num}|merge_sha=${c.sha}|reason=merge-base-not-ancestor-of-merge|note=pr-file-scope-remains-complete-first-parent-to-merge-branch-commit-measurement-is-partial`);
            } else if (shallow) {
              // Available merge base that differs from the first parent
              // (synced branches): the same measured-history membership test
              // applies. A boundary outside p1..p2 is unrelated main-side or
              // shared older ancestry and never truncates this PR; only a
              // boundary inside the measured p1..p2 history makes the
              // measurement partial.
              const truncator = boundaryTruncatesBranch(opts.repo, p1, p2, branch.map((b) => b.sha));
              if (truncator === null) {
                branchHistoryState = 'unavailable';
                unsupported.branch_history_incomplete++;
                emit(`TOPOLOGY|branch_measurement_incomplete|pr=${num}|merge_sha=${c.sha}|reason=branch-history-unreadable|note=pr-file-scope-remains-complete-first-parent-to-merge-branch-commit-measurement-is-unavailable`);
              } else if (truncator) {
                branchHistoryState = 'shallow-cut';
                unsupported.branch_history_incomplete++;
                emit(`TOPOLOGY|branch_measurement_incomplete|pr=${num}|merge_sha=${c.sha}|reason=shallow-boundary-truncates-branch-history|boundary=${truncator}|note=pr-file-scope-complete-and-visible-branch-commits-attributed-only-history-below-the-cut-is-partial`);
              }
            }
          }
        }
      }
      totalBranchCommits += branch.length;
      const pr = {
        number: num,
        mergeSha: c.sha,
        mergeTime: c.time,
        subject: c.subject,
        branch,
        commits: branch.length,
        files: prFiles,
        nonRecordFiles,
        touchedRecordFiles,
        addedRecordFiles,
        firstCommitTime: branch.length ? Math.min(...branch.map((b) => b.time)) : c.time,
        branchHistoryState,
        recordEvents: [],
        primaryTask: null,
        kind: 'implementation_no_record_change',
      };
      if (addedRecordFiles.length === 1) pr.primaryTask = path.posix.basename(addedRecordFiles[0], '.md');
      else if (addedRecordFiles.length === 0 && touchedRecordFiles.length === 1) pr.primaryTask = path.posix.basename(touchedRecordFiles[0], '.md');

      if (touchedRecordFiles.length > 0) {
        if (branchHistoryState !== 'complete' && branch.length === 0) {
          // Branch ancestry is unavailable (shallow cut or missing objects):
          // the landed record files are measured from the merge diff, but no
          // per-commit event attribution is possible. Disclose it instead of
          // guessing a category.
          emit(`TOPOLOGY|record_attribution_unavailable|pr=${num}|merge_sha=${c.sha}|landed_record_files=${touchedRecordFiles.length}|reason=branch-ancestry-unavailable`);
        }
        for (const b of branch) {
          if (b.parents.length === 0) {
            // A shallow boundary cut makes the oldest visible branch commit a
            // parentless root: its diff is the whole tree, so it can never be
            // attributed to a record event. A boundary root is never counted
            // as a nested merge.
            unsupported.branch_commits_unattributable++;
            emit(`TOPOLOGY|branch_commit_unattributable|pr=${num}|sha=${b.sha}|reason=shallow-boundary-root-no-parent-history`);
            continue;
          }
          if (b.parents.length !== 1) {
            unsupported.nested_branch_merges++;
            emit(`TOPOLOGY|unsupported_branch_merge|pr=${num}|sha=${b.sha}|parents=${b.parents.length}`);
            continue;
          }
          const commitDiff = runGit(opts.repo, ['diff-tree', '--no-commit-id', '-r', '--no-renames', '--name-status', '--root', b.sha]).stdout;
          for (const ch of parseNameStatus(commitDiff)) {
            if (!isTaskRecordPath(ch.file)) continue;
            const fileTask = path.posix.basename(ch.file, '.md');
            let category;
            if (ch.status === 'A') category = 'initial_creation';
            else if (ch.status !== 'M') category = 'ambiguous_association';
            else if (!pr.primaryTask) category = 'ambiguous_association';
            else if (fileTask !== pr.primaryTask) category = 'unrelated_record_edit';
            else if (nonRecordFiles.length === 0 && addedRecordFiles.length === 0) category = 'dedicated_reconciliation';
            else category = 'bundled_update';
            pr.recordEvents.push({ category, commit: b.sha, file: ch.file, status: ch.status, task: fileTask });
          }
        }
        const cats = new Set(pr.recordEvents.map((e) => e.category));
        if (branchHistoryState !== 'complete' && pr.recordEvents.length === 0) pr.kind = 'record_events_unattributed';
        else if (nonRecordFiles.length > 0) pr.kind = addedRecordFiles.length > 0 ? 'implementation_with_record_creation' : 'mixed_with_record_update';
        else if (addedRecordFiles.length > 0 && pr.recordEvents.every((e) => e.category === 'initial_creation')) pr.kind = 'record_creation_only';
        else if (pr.recordEvents.length > 0 && pr.recordEvents.every((e) => e.category === 'dedicated_reconciliation')) pr.kind = 'dedicated_reconciliation';
        else if (cats.has('unrelated_record_edit')) pr.kind = 'unrelated_record_edit';
        else if (cats.has('ambiguous_association')) pr.kind = 'ambiguous_association';
        else pr.kind = 'other';
      }
      prs.push(pr);
    } else {
      if (c.parents.length === 1) {
        const diff = runGit(opts.repo, ['diff-tree', '--no-commit-id', '-r', '--no-renames', '--name-status', '--root', c.sha]).stdout;
        const recChanges = parseNameStatus(diff).filter((x) => isTaskRecordPath(x.file));
        if (recChanges.length) {
          unsupported.direct_commits_with_record_changes++;
          emit(`TOPOLOGY|direct_commit_record_change|sha=${c.sha}|record_files=${recChanges.length}|classification=unsupported_first_parent_direct_commit`);
        }
      }
    }
  }

  const totals = {
    all_prs: prs.length,
    all_branch_commits: totalBranchCommits,
    prs_with_record_changes: prs.filter((p) => p.touchedRecordFiles.length > 0).length,
    record_events: 0,
    initial_creation: 0,
    bundled_update: 0,
    dedicated_reconciliation: 0,
    unrelated_record_edit: 0,
    ambiguous_association: 0,
    dedicated_prs: 0,
    implementation_prs: 0,
    record_events_unattributed: prs.filter((p) => p.kind === 'record_events_unattributed').length,
  };
  for (const pr of prs) {
    if (pr.kind === 'dedicated_reconciliation') totals.dedicated_prs++;
    if (pr.kind === 'implementation_with_record_creation' || pr.kind === 'mixed_with_record_update') totals.implementation_prs++;
    for (const e of pr.recordEvents) {
      totals.record_events++;
      totals[e.category]++;
    }
  }
  const allTaskRecordFiles = listFiles(opts.repo, rev, 'docs/tasks').filter(isTaskRecordPath);
  const authzByTask = new Map();
  let corpusAuthzCheckpoints = 0;
  let corpusRecordsWithAuthz = 0;
  const corpusAuthzIds = new Set();
  for (const f of allTaskRecordFiles) {
    const buf = readBlob(opts.repo, rev, f);
    if (!buf) continue;
    const text = normalized(buf);
    const ids = authzIdsFromText(text);
    const task = path.posix.basename(f, '.md');
    authzByTask.set(task, { path: f, checkpoints: ids.length, ids });
    corpusAuthzCheckpoints += ids.length;
    if (ids.length) corpusRecordsWithAuthz++;
    for (const id of ids) corpusAuthzIds.add(id);
  }

  for (const pr of prs) {
    if (pr.touchedRecordFiles.length === 0) continue;
    const recAdds = pr.recordEvents.filter((e) => e.category === 'initial_creation').length;
    const recUpdates = pr.recordEvents.filter((e) => e.category !== 'initial_creation').length;
    emit(`PR|number=${pr.number}|merge_sha=${pr.mergeSha}|merge_time=${pr.mergeTime}|kind=${pr.kind}|commits=${pr.commits}|files=${pr.files.length}|non_record_files=${pr.nonRecordFiles.length}|record_files=${pr.touchedRecordFiles.length}|record_additions=${recAdds}|record_updates=${recUpdates}|branch_history=${pr.branchHistoryState}|first_commit_to_merge_seconds=${pr.mergeTime - pr.firstCommitTime}|first_commit_to_merge_label=calendar-span-not-active-labor`);
  }

  const w1Regex = /(?:^|-)w1-[2345]-/;
  const w1Prs = prs.filter((p) => p.touchedRecordFiles.some((f) => w1Regex.test(path.posix.basename(f, '.md'))));
  const w1Tasks = [...new Set(w1Prs.flatMap((p) => p.touchedRecordFiles.map((f) => path.posix.basename(f, '.md')).filter((t) => w1Regex.test(t))))].sort();
  const w1 = {
    prs: w1Prs.length,
    commits: w1Prs.reduce((a, p) => a + p.commits, 0),
    initial_creation: w1Prs.reduce((a, p) => a + p.recordEvents.filter((e) => e.category === 'initial_creation').length, 0),
    bundled_update: w1Prs.reduce((a, p) => a + p.recordEvents.filter((e) => e.category === 'bundled_update').length, 0),
    dedicated_update: w1Prs.reduce((a, p) => a + p.recordEvents.filter((e) => e.category === 'dedicated_reconciliation').length, 0),
    dedicated_prs: w1Prs.filter((p) => p.kind === 'dedicated_reconciliation').length,
    implementation_prs: w1Prs.filter((p) => p.kind === 'implementation_with_record_creation' || p.kind === 'mixed_with_record_update').length,
    unrelated_record_edit: w1Prs.reduce((a, p) => a + p.recordEvents.filter((e) => e.category === 'unrelated_record_edit').length, 0),
    ambiguous_association: w1Prs.reduce((a, p) => a + p.recordEvents.filter((e) => e.category === 'ambiguous_association').length, 0),
    recorded_authz: w1Tasks.reduce((a, t) => a + (authzByTask.get(t)?.checkpoints || 0), 0),
    scope_change_files: w1Tasks.reduce((a, t) => a + listFiles(opts.repo, rev, 'docs/tasks').filter((f) => isScopeChangePath(f) && path.posix.basename(f).startsWith(`${t}.`)).length, 0),
  };
  emit(`SAMPLE|w1.2-w1.5|prs=${w1.prs}|commits=${w1.commits}|initial_creation=${w1.initial_creation}|bundled_updates=${w1.bundled_update}|dedicated_updates=${w1.dedicated_update}|dedicated_prs=${w1.dedicated_prs}|implementation_prs=${w1.implementation_prs}|unrelated_record_edits=${w1.unrelated_record_edit}|ambiguous_associations=${w1.ambiguous_association}|recorded_authz_checkpoints=${w1.recorded_authz}|scope_change_files=${w1.scope_change_files}`);
  for (const t of w1Tasks) {
    const f = authzByTask.get(t);
    if (f) emit(`AUTHZ_SAMPLE|task=${t}|recorded_checkpoints=${f.checkpoints}|unique_ids=${f.ids.length}|path=${f.path}`);
  }

  // Pair each dedicated reconciliation PR with the nearest earlier non-dedicated PR touching the same task.
  const pairs = [];
  for (const rec of prs.filter((p) => p.kind === 'dedicated_reconciliation')) {
    const task = rec.recordEvents[0]?.task || rec.primaryTask;
    const candidates = prs.filter((p) => p.number !== rec.number && p.mergeTime < rec.mergeTime && p.kind !== 'dedicated_reconciliation' && p.touchedRecordFiles.some((f) => path.posix.basename(f, '.md') === task));
    if (candidates.length === 0) continue;
    const impl = candidates.reduce((a, b) => (b.mergeTime > a.mergeTime ? b : a));
    pairs.push({ task, impl, rec, gap: rec.mergeTime - impl.mergeTime });
  }
  for (const pair of pairs) {
    emit(`RECONCILIATION_PAIR|task=${pair.task}|implementation_pr=${pair.impl.number}|implementation_kind=${pair.impl.kind}|implementation_commits=${pair.impl.commits}|implementation_files=${pair.impl.files.length}|reconciliation_pr=${pair.rec.number}|reconciliation_commits=${pair.rec.commits}|reconciliation_files=${pair.rec.files.length}|merge_gap_seconds=${pair.gap}|merge_gap_label=calendar-gap-not-active-labor`);
  }
  const w1Pairs = pairs.filter((p) => w1Regex.test(p.task));
  if (w1Pairs.length) {
    emit(`RECONCILIATION|sample=w1.2-w1.5|pairs=${w1Pairs.length}|implementation_prs=${w1.implementation_prs}|dedicated_prs=${w1.dedicated_prs}|extra_prs=${w1Pairs.length}|implementation_commits=${w1Pairs.reduce((a, p) => a + p.impl.commits, 0)}|dedicated_commits=${w1Pairs.reduce((a, p) => a + p.rec.commits, 0)}|extra_commits=${w1Pairs.reduce((a, p) => a + p.rec.commits, 0)}|dedicated_files=${w1Pairs.reduce((a, p) => a + p.rec.files.length, 0)}|merge_gap_seconds_min=${Math.min(...w1Pairs.map((p) => p.gap))}|merge_gap_seconds_max=${Math.max(...w1Pairs.map((p) => p.gap))}|merge_gap_label=calendar-gap-not-active-labor`);
  }

  emit(`LIFECYCLE_TOTAL|history_scope=${shallow ? 'available-shallow-history' : 'full-available-history'}|all_prs=${totals.all_prs}|all_branch_commits=${totals.all_branch_commits}|prs_with_record_changes=${totals.prs_with_record_changes}|record_change_events=${totals.record_events}|initial_creation=${totals.initial_creation}|bundled_updates=${totals.bundled_update}|dedicated_reconciliation_events=${totals.dedicated_reconciliation}|unrelated_record_edits=${totals.unrelated_record_edit}|ambiguous_associations=${totals.ambiguous_association}|dedicated_reconciliation_prs=${totals.dedicated_prs}|implementation_record_prs=${totals.implementation_prs}|record_events_unattributed_prs=${totals.record_events_unattributed}|unsupported_merge_no_pr_subject=${unsupported.merge_no_pr_subject}|unsupported_merge_octopus=${unsupported.merge_octopus}|unsupported_direct_commits_with_record_changes=${unsupported.direct_commits_with_record_changes}|unsupported_nested_branch_merges=${unsupported.nested_branch_merges}|branch_commits_unattributable=${unsupported.branch_commits_unattributable}|branch_measurements_incomplete=${unsupported.branch_history_incomplete}`);
  emit(`AUTHZ_CORPUS|records_with_authz=${corpusRecordsWithAuthz}|recorded_checkpoints=${corpusAuthzCheckpoints}|unique_ids=${corpusAuthzIds.size}|scope_change_files=${listFiles(opts.repo, rev, 'docs/tasks').filter(isScopeChangePath).length}`);
  emit('INTERACTION_UNMEASURED|metric=actual_human_messages|status=not-measured|reason=Git history and Task Records do not contain a full message transcript');
  emit('INTERACTION_UNMEASURED|metric=approval_interruptions|status=not-measured|reason=recorded AUTHZ checkpoints are not human interruptions; no transcript input was supplied');
  emit('INTERACTION_UNMEASURED|metric=active_labor|status=not-measured|reason=merge and commit timestamps are calendar time, not active labor');
  emit('INTERACTION_NOTE|recorded_authz_checkpoints=counter|human_messages=not-measured|approval_interruptions=not-measured');

  strictCompare('lifecycle', opts, rev, {
    w1_prs: w1.prs,
    w1_commits: w1.commits,
    w1_initial_creation: w1.initial_creation,
    w1_bundled_updates: w1.bundled_update,
    w1_dedicated_updates: w1.dedicated_update,
    w1_dedicated_prs: w1.dedicated_prs,
    w1_implementation_prs: w1.implementation_prs,
    w1_unrelated_record_edits: w1.unrelated_record_edit,
    w1_ambiguous_associations: w1.ambiguous_association,
    w1_recorded_authz: w1.recorded_authz,
  });
}

function sliceInfo(buf, selector) {
  const text = normalized(buf);
  const normalizedBuf = Buffer.from(text, 'utf8');
  if (selector === 'full') {
    return { rawBytes: buf.length, normalizedBytes: normalizedBuf.length, text, proxyTokens: proxyTokens(normalizedBuf.length), access: 'full' };
  }
  const m = selector.match(/^first:(\d+)$/);
  if (!m) throw new CliError('BAD_SELECTOR', `unsupported read selector: ${selector}`);
  const n = parseInt(m[1], 10);
  let end = normalizedBuf.length;
  let seen = 0;
  for (let i = 0; i < normalizedBuf.length; i++) {
    if (normalizedBuf[i] === 0x0a) {
      seen++;
      if (seen === n) {
        end = i + 1;
        break;
      }
    }
  }
  const slice = normalizedBuf.subarray(0, end);
  return { rawBytes: buf.length, normalizedBytes: end, text: slice.toString('utf8'), proxyTokens: proxyTokens(end), access: 'excerpt' };
}

function selectMedianRecord(records, level, preferForm) {
  const tiers = [];
  if (preferForm) tiers.push(records.filter((r) => r.level === level && r.completion === 'completed' && r.form === preferForm));
  tiers.push(records.filter((r) => r.level === level && r.completion === 'completed'));
  tiers.push(records.filter((r) => r.level === level));
  for (const tier of tiers) {
    if (tier.length) {
      const sorted = [...tier].sort((a, b) => a.proxyTokens - b.proxyTokens || a.path.localeCompare(b.path));
      const rec = sorted[Math.floor((sorted.length - 1) / 2)];
      return { record: rec, tierCount: tier.length, selection: 'median-lexicographic-tiebreak' };
    }
  }
  return null;
}

const READ_VIEWS = { minimal: 1, default: 2, extended: 4 };

function summarizeReadEdgeViews(edges) {
  const byView = {};
  for (const [name, maxAperture] of Object.entries(READ_VIEWS)) {
    const chosen = edges.filter((e) => e.aperture <= maxAperture);
    const present = chosen.filter((e) => e.status === 'present');
    const absent = chosen.filter((e) => e.status === 'absent');
    let cumulativeBytes = 0;
    let cumulativeProxyTokens = 0;
    let mandatoryBytes = 0;
    let conditionalBytes = 0;
    let taskPayloadBytes = 0;
    let fullFileBytes = 0;
    let excerptBytes = 0;
    let fullFileEvents = 0;
    let excerptEvents = 0;
    let mandatoryEvents = 0;
    let conditionalEvents = 0;
    const perPath = new Map();
    for (const e of present) {
      cumulativeBytes += e.normalizedBytes;
      cumulativeProxyTokens += e.proxyTokens;
      if (e.requirement === 'mandatory') { mandatoryBytes += e.normalizedBytes; mandatoryEvents++; }
      else { conditionalBytes += e.normalizedBytes; conditionalEvents++; }
      if (e.category === 'task-payload') taskPayloadBytes += e.normalizedBytes;
      if (e.access === 'full') { fullFileBytes += e.normalizedBytes; fullFileEvents++; }
      else { excerptBytes += e.normalizedBytes; excerptEvents++; }
      const prev = perPath.get(e.path);
      if (!prev || e.normalizedBytes > prev.bytes) perPath.set(e.path, { bytes: e.normalizedBytes, edge: e });
    }
    let uniqueBytes = 0;
    let uniqueProxyTokens = 0;
    for (const p of perPath.values()) { uniqueBytes += p.bytes; uniqueProxyTokens += proxyTokens(p.bytes); }
    byView[name] = {
      view: name,
      presentEdges: present,
      perPath,
      events: present.length,
      fullFileEvents,
      excerptEvents,
      mandatoryEvents,
      conditionalEvents,
      absentEdges: absent.length,
      cumulativeBytes,
      uniqueBytes,
      repeatedBytes: cumulativeBytes - uniqueBytes,
      cumulativeProxyTokens,
      uniqueProxyTokens,
      fullFileBytes,
      excerptBytes,
      mandatoryBytes,
      conditionalBytes,
      ceremonyContextBytes: cumulativeBytes - taskPayloadBytes,
      taskPayloadBytes,
    };
  }
  return byView;
}

function tokenizeSlices(slices) {
  if (!slices.size) return { status: 'unmeasured', reason: 'no-present-chain-slices' };
  const payload = JSON.stringify({ slices: Object.fromEntries(slices) });
  const py = [
    'import sys, json',
    'try:',
    '    import tiktoken',
    'except Exception:',
    '    print(json.dumps({"status":"unmeasured","reason":"tiktoken-unavailable"})); sys.exit(0)',
    'import socket',
    'def _blocked(*args, **kwargs):',
    '    raise OSError("network disabled by offline tokenizer")',
    'socket.socket = _blocked',
    'socket.create_connection = _blocked',
    'data = json.load(sys.stdin)',
    'try:',
    '    encs = {n: tiktoken.get_encoding(n) for n in ("cl100k_base", "o200k_base")}',
    'except Exception:',
    '    print(json.dumps({"status":"unmeasured","reason":"encodings-unavailable-or-not-cached-offline"})); sys.exit(0)',
    'out = {}',
    'for key, text in data["slices"].items():',
    '    out[key] = {n: len(enc.encode(text)) for n, enc in encs.items()}',
    'print(json.dumps({"status":"measured","version": tiktoken.__version__, "counts": out}))',
  ].join('\n');
  const res = spawnSync('python3', ['-c', py], { input: payload, encoding: 'utf8', maxBuffer: 128 * 1024 * 1024 });
  if (res.error) return { status: 'unmeasured', reason: 'python3-unavailable' };
  if (res.status !== 0) return { status: 'unmeasured', reason: 'python3-tokenizer-error' };
  try {
    const parsed = JSON.parse(res.stdout.trim());
    if (parsed.status !== 'measured') return { status: 'unmeasured', reason: parsed.reason || 'tokenizer-unavailable' };
    return parsed;
  } catch {
    return { status: 'unmeasured', reason: 'tokenizer-invalid-output' };
  }
}

function runReadChain(opts) {
  const rev = resolveRev(opts.repo, opts.rev);
  const blobCache = new Map();
  const { records } = loadCorpus(opts.repo, rev, blobCache);
  const l2 = selectMedianRecord(records, 'L2', 'Lite');
  const l3 = selectMedianRecord(records, 'L3', 'Full');
  const profiles = opts.profile === 'both' ? ['balanced', 'lite'] : [opts.profile];
  const directivePath = (profile) => (profile === 'lite' ? 'templates/agent-directive-lite-template.md' : 'templates/agent-directive-template.md');
  const targetFixture = 'scripts/tests/fixtures/ce-capture/ce-escalation/src/auth/session.ts';

  emit(`PROVENANCE|tool=measure-w2-baseline|mode=read-chain|rev=${rev}|raw_bytes=git-blob|normalized_bytes=cr-stripped|convention=${CONVENTION}|execution=illustrative-static-model-not-executed`);
  emit('READ_CHAIN_PROVENANCE|execution=not-executed|note=illustrative policy-derived reads; no agent executed these chains; observed host telemetry is reported only by session mode');
  emit('READ_CHAIN_OBSERVED|category=observed-host-telemetry|status=UNMEASURED|reason=W2.1b live sessions are not authorized; static chains are not execution evidence');
  emit('READ_CHAIN_UNMEASURED|field=task-specific-diff|status=not-measured|reason=task diff size varies; source fixture is illustrative task payload');
  emit('READ_CHAIN_UNMEASURED|field=conditional-specification|status=not-measured|reason=Minimal Planning creates no spec; Full Planning adds one task-selected member (see existing ceremony spec band)');

  if (l2) emit(`READ_CHAIN_SAMPLE|chain=L2-pr|level=L2|selection=median-completed-Lite-median-proxy-tokens|path=${l2.record.path}|proxy_tokens=${l2.record.proxyTokens}|eligible_records=${l2.tierCount}`);
  else emit('READ_CHAIN_SAMPLE|chain=L2-pr|status=UNMEASURED|reason=no-eligible-L2-record');
  if (l3) emit(`READ_CHAIN_SAMPLE|chain=L3-release|level=L3|selection=median-completed-Full-median-proxy-tokens|path=${l3.record.path}|proxy_tokens=${l3.record.proxyTokens}|eligible_records=${l3.tierCount}`);
  else emit('READ_CHAIN_SAMPLE|chain=L3-release|status=UNMEASURED|reason=no-eligible-L3-record');

  const chains = [
    {
      name: 'L0-direct', level: 'L0', scenario: 'direct', edges: (profile) => [
        { id: 'directive', path: directivePath(profile), selector: 'full', requirement: 'mandatory', aperture: 0, category: 'directive' },
      ],
    },
    {
      name: 'L1-fix', level: 'L1', scenario: 'bug-fix', edges: (profile) => [
        { id: 'directive', path: directivePath(profile), selector: 'full', requirement: 'mandatory', aperture: 0, category: 'directive' },
        { id: 'fix-workflow', path: 'workflows/fix.md', selector: 'full', requirement: 'mandatory', aperture: 1, category: 'workflow' },
        { id: 'target-excerpt', path: targetFixture, selector: 'first:15', requirement: 'mandatory', aperture: 1, category: 'task-payload' },
        { id: 'project-config', path: 'PROMPTKIT.md', selector: 'full', requirement: 'conditional', aperture: 1, category: 'project' },
        { id: 'state', path: 'docs/STATE.md', selector: 'full', requirement: 'conditional', aperture: 1, category: 'project' },
        { id: 'verification-protocol', path: 'protocols/code-quality-gate.md', selector: 'full', requirement: 'conditional', aperture: 2, category: 'protocol' },
        { id: 'commit-workflow', path: 'workflows/commit.md', selector: 'full', requirement: 'conditional', aperture: 2, category: 'workflow' },
        { id: 'context-economy', path: 'protocols/context-economy.md', selector: 'full', requirement: 'conditional', aperture: 3, category: 'protocol' },
        { id: 'route-workflow', path: 'workflows/route.md', selector: 'full', requirement: 'conditional', aperture: 3, category: 'workflow' },
        { id: 'target-full', path: targetFixture, selector: 'full', requirement: 'conditional', aperture: 4, category: 'task-payload' },
      ],
    },
    {
      name: 'L2-pr', level: 'L2', scenario: 'pull-request', edges: (profile) => [
        { id: 'directive', path: directivePath(profile), selector: 'full', requirement: 'mandatory', aperture: 0, category: 'directive' },
        { id: 'pr-workflow', path: 'workflows/pr.md', selector: 'full', requirement: 'mandatory', aperture: 1, category: 'workflow' },
        ...(l2 ? [
          { id: 'task-record-excerpt', path: l2.record.path, selector: 'first:60', requirement: 'mandatory', aperture: 1, category: 'task-record' },
          { id: 'task-record-full', path: l2.record.path, selector: 'full', requirement: 'conditional', aperture: 4, category: 'task-record' },
        ] : []),
        { id: 'target-excerpt', path: targetFixture, selector: 'first:15', requirement: 'mandatory', aperture: 1, category: 'task-payload' },
        { id: 'project-config', path: 'PROMPTKIT.md', selector: 'full', requirement: 'conditional', aperture: 1, category: 'project' },
        { id: 'state', path: 'docs/STATE.md', selector: 'full', requirement: 'conditional', aperture: 1, category: 'project' },
        { id: 'pr-template', path: 'templates/pull-request-template.md', selector: 'full', requirement: 'mandatory', aperture: 2, category: 'template' },
        { id: 'verification-protocol', path: 'protocols/code-quality-gate.md', selector: 'full', requirement: 'conditional', aperture: 2, category: 'protocol' },
        { id: 'context-economy', path: 'protocols/context-economy.md', selector: 'full', requirement: 'conditional', aperture: 3, category: 'protocol' },
        { id: 'route-workflow', path: 'workflows/route.md', selector: 'full', requirement: 'conditional', aperture: 3, category: 'workflow' },
        { id: 'target-full', path: targetFixture, selector: 'full', requirement: 'conditional', aperture: 4, category: 'task-payload' },
      ],
    },
    {
      name: 'L3-release', level: 'L3', scenario: 'release', edges: (profile) => [
        { id: 'directive', path: directivePath(profile), selector: 'full', requirement: 'mandatory', aperture: 0, category: 'directive' },
        { id: 'ship-workflow', path: 'workflows/ship.md', selector: 'full', requirement: 'mandatory', aperture: 1, category: 'workflow' },
        ...(l3 ? [
          { id: 'task-record-excerpt', path: l3.record.path, selector: 'first:60', requirement: 'mandatory', aperture: 1, category: 'task-record' },
          { id: 'task-record-full', path: l3.record.path, selector: 'full', requirement: 'conditional', aperture: 4, category: 'task-record' },
        ] : []),
        { id: 'project-config', path: 'PROMPTKIT.md', selector: 'full', requirement: 'conditional', aperture: 1, category: 'project' },
        { id: 'verification-protocol', path: 'protocols/code-quality-gate.md', selector: 'full', requirement: 'conditional', aperture: 2, category: 'protocol' },
        { id: 'context-economy', path: 'protocols/context-economy.md', selector: 'full', requirement: 'conditional', aperture: 3, category: 'protocol' },
        { id: 'route-workflow', path: 'workflows/route.md', selector: 'full', requirement: 'conditional', aperture: 3, category: 'workflow' },
      ],
    },
  ];

  const slices = new Map();
  const chainResults = [];
  for (const chain of chains) {
    for (const profile of profiles) {
      const edges = [];
      for (const def of chain.edges(profile)) {
        const buf = readBlob(opts.repo, rev, def.path, blobCache);
        if (!buf) {
          if (def.requirement === 'mandatory') throw new CliError('MISSING_REQUIRED_READ_CHAIN_FILE', `${rev}:${def.path} (${chain.name}/${profile}/${def.id})`);
          edges.push({ ...def, status: 'absent', rawBytes: 0, normalizedBytes: 0, proxyTokens: 0, access: def.selector === 'full' ? 'full' : 'excerpt', contentKey: null });
        } else {
          const info = sliceInfo(buf, def.selector);
          const contentKey = `${def.path}|${def.selector}`;
          if (!slices.has(contentKey)) slices.set(contentKey, info.text);
          edges.push({ ...def, status: 'present', rawBytes: info.rawBytes, normalizedBytes: info.normalizedBytes, proxyTokens: info.proxyTokens, access: info.access, contentKey });
        }
      }
      for (const e of edges) {
        emit(`READ_CHAIN_EDGE|chain=${chain.name}|profile=${profile}|edge=${e.id}|path=${e.path}|selector=${e.selector}|access=${e.access}|requirement=${e.requirement}|aperture=Z${e.aperture}|category=${e.category}|status=${e.status}|raw_bytes=${e.rawBytes}|normalized_bytes=${e.normalizedBytes}|proxy_tokens=${e.proxyTokens}`);
      }
      const views = summarizeReadEdgeViews(edges);
      for (const name of Object.keys(READ_VIEWS)) {
        const v = views[name];
        emit(`READ_CHAIN|chain=${chain.name}|level=${chain.level}|scenario=${chain.scenario}|profile=${profile}|view=${name}|events=${v.events}|full_file_events=${v.fullFileEvents}|excerpt_events=${v.excerptEvents}|mandatory_events=${v.mandatoryEvents}|conditional_events=${v.conditionalEvents}|absent_edges=${v.absentEdges}|cumulative_bytes=${v.cumulativeBytes}|unique_bytes=${v.uniqueBytes}|repeated_bytes=${v.repeatedBytes}|cumulative_proxy_tokens=${v.cumulativeProxyTokens}|unique_proxy_tokens=${v.uniqueProxyTokens}|full_file_bytes=${v.fullFileBytes}|excerpt_bytes=${v.excerptBytes}|mandatory_bytes=${v.mandatoryBytes}|conditional_bytes=${v.conditionalBytes}|ceremony_context_bytes=${v.ceremonyContextBytes}|task_payload_bytes=${v.taskPayloadBytes}|unique_bytes_definition=content-coverage-sum-largest-read-extent-per-path-not-distinct-line-content`);
      }
      chainResults.push({ chain, profile, edges, views });
    }
  }

  let tokenizer = { status: 'unmeasured', reason: 'disabled-by-flag' };
  if (opts.tokenizer !== 'off') tokenizer = tokenizeSlices(slices);
  if (tokenizer.status !== 'measured') {
    emit(`TOKENIZER_UNMEASURED|status=UNMEASURED|reason=${tokenizer.reason || 'unavailable'}`);
  } else {
    emit(`TOKENIZER_PROVENANCE|status=measured|version=${tokenizer.version}|encodings=cl100k_base,o200k_base|note=separate-category-not-gated-proxy`);
    for (const r of chainResults) {
      for (const name of Object.keys(READ_VIEWS)) {
        const summary = r.views[name];
        for (const encoding of ['cl100k_base', 'o200k_base']) {
          let cumulative = 0;
          let unique = 0;
          for (const e of summary.presentEdges) {
            const count = tokenizer.counts[e.contentKey]?.[encoding];
            if (typeof count === 'number') cumulative += count;
          }
          for (const p of summary.perPath.values()) {
            const count = tokenizer.counts[p.edge.contentKey]?.[encoding];
            if (typeof count === 'number') unique += count;
          }
          emit(`TOKENIZER_VIEW|chain=${r.chain.name}|profile=${r.profile}|view=${name}|encoding=${encoding}|cumulative_tokens=${cumulative}|unique_tokens=${unique}|repeated_or_overlap_tokens=${cumulative - unique}`);
        }
      }
    }
  }

  const checks = {};
  for (const r of chainResults) {
    for (const name of Object.keys(READ_VIEWS)) {
      checks[`${r.chain.name}_${r.profile}_${name}_cumulative_bytes`] = r.views[name].cumulativeBytes;
      checks[`${r.chain.name}_${r.profile}_${name}_unique_bytes`] = r.views[name].uniqueBytes;
    }
  }
  strictCompare('readChain', opts, rev, checks);
}

function classifyReadPath(p) {
  const s = p.toLowerCase();
  if (/workflows\//.test(s)) return 'workflow';
  if (/protocols\//.test(s)) return 'protocol';
  if (/templates\//.test(s)) return 'template';
  if (/docs\/tasks\//.test(s)) return 'task-record';
  if (/docs\/specs\//.test(s)) return 'spec';
  if (/docs\/state\.md$/.test(s)) return 'state';
  if (/promptkit\.md$/.test(s)) return 'project';
  if (/docs\//.test(s)) return 'docs';
  return 'source-or-other';
}

function isSafeTokenCount(v) {
  return typeof v === 'number' && Number.isInteger(v) && v >= 0 && Number.isSafeInteger(v);
}

const USAGE_FIELDS = ['input_tokens', 'output_tokens', 'thinking_tokens', 'cache_read_tokens', 'total_tokens'];

function parseSessionFile(file, label) {
  let content;
  try {
    content = fs.readFileSync(file, 'utf8');
  } catch (e) {
    throw new CliError('SESSION_UNREADABLE', `cannot read session file: ${file}`);
  }
  if (!content.trim()) throw new CliError('EMPTY_SESSION_FILE', `${file}: session file contains no events`);
  const usage = { rows: 0, input_tokens: 0, output_tokens: 0, thinking_tokens: 0, cache_read_tokens: 0, total_tokens: 0 };
  const usageFieldCounts = { input_tokens: 0, output_tokens: 0, thinking_tokens: 0, cache_read_tokens: 0, total_tokens: 0 };
  let agentResponseSteps = 0;
  let usageBearingResponses = 0;
  let responsesWithMissingUsage = 0;
  let rejectedUsageValues = 0;
  let model = 'unknown';
  let cwd = '';
  let userInputEvents = 0;
  const reads = [];
  let lineNo = 0;
  for (const rawLine of content.split(/\r?\n/)) {
    lineNo++;
    if (!rawLine.trim()) continue;
    let o;
    try { o = JSON.parse(rawLine); } catch { throw new CliError('MALFORMED_JSONL', `${file}:${lineNo}`); }
    if (o === null || typeof o !== 'object' || Array.isArray(o)) throw new CliError('MALFORMED_JSONL', `${file}:${lineNo}: expected JSON object`);
    if (typeof o.event !== 'string') throw new CliError('UNSUPPORTED_SESSION_SCHEMA', `${file}:${lineNo}: missing string event`);
    if (!['init', 'step_update', 'result'].includes(o.event)) throw new CliError('UNSUPPORTED_SESSION_SCHEMA', `${file}:${lineNo}: unsupported event ${o.event}`);
    if (o.event === 'result') continue;
    if (o.event === 'init') {
      if (o.init === null || typeof o.init !== 'object' || Array.isArray(o.init)) throw new CliError('UNSUPPORTED_SESSION_SCHEMA', `${file}:${lineNo}: init payload is not an object`);
      if (o.init.model) model = String(o.init.model);
      if (o.init.cwd) cwd = String(o.init.cwd).replace(/\\/g, '/').replace(/\/$/, '');
      continue;
    }
    if (o.step_update === null || typeof o.step_update !== 'object' || Array.isArray(o.step_update)) throw new CliError('UNSUPPORTED_SESSION_SCHEMA', `${file}:${lineNo}: step_update payload is not an object`);
    const su = o.step_update;
    if (su.step_type === 'user_input') userInputEvents++;
    if (su.step_type === 'agent_response') {
      agentResponseSteps++;
      if (su.usage === null || su.usage === undefined || su.usage === false) {
        responsesWithMissingUsage++;
      } else if (typeof su.usage !== 'object' || Array.isArray(su.usage)) {
        throw new CliError('UNSUPPORTED_SESSION_SCHEMA', `${file}:${lineNo}: usage payload is not an object`);
      } else {
        usage.rows++;
        usageBearingResponses++;
        let malformed = false;
        for (const k of USAGE_FIELDS) {
          if (su.usage[k] === undefined) continue;
          if (!isSafeTokenCount(su.usage[k])) { malformed = true; continue; }
          usage[k] += su.usage[k];
          usageFieldCounts[k]++;
        }
        for (const k of Object.keys(su.usage)) {
          if (!USAGE_FIELDS.includes(k)) { malformed = true; }
        }
        if (malformed) {
          rejectedUsageValues++;
          throw new CliError('INVALID_USAGE_VALUE', `${file}:${lineNo}: usage token values must be non-negative safe integers in known fields (negative, fractional, unsafe, array, or unknown-field values are rejected)`);
        }
      }
    }
    if (su.step_type === 'tool' && su.state === 'DONE') {
      const name = su.tool_name || su.tool_info?.name || '';
      if (name !== 'read_file') continue;
      const params = su.tool_info?.parameters || {};
      const rawPath = params.Path || params.path || '';
      let rel = String(rawPath).replace(/\\/g, '/');
      if (cwd && rel.startsWith(`${cwd}/`)) rel = rel.slice(cwd.length + 1);
      rel = rel.replace(/^\.\//, '');
      const start = params.StartLine !== undefined && params.StartLine !== null && params.StartLine !== '' ? parseInt(params.StartLine, 10) : null;
      const end = params.EndLine !== undefined && params.EndLine !== null && params.EndLine !== '' ? parseInt(params.EndLine, 10) : null;
      const access = (start !== null || end !== null) ? 'excerpt' : 'full';
      const out = String(su.tool_info?.output || '');
      const m = out.match(/(\d+)\s+lines?,\s*(\d+)\s+bytes?/i);
      const bytes = m ? parseInt(m[2], 10) : null;
      reads.push({ path: rel, access, start, end, bytes, className: classifyReadPath(rel) });
    }
  }
  const tokenFields = {};
  for (const k of USAGE_FIELDS) {
    tokenFields[k] = usage.rows > 0 && usageFieldCounts[k] === usage.rows ? usage[k] : null;
  }
  // Coverage categories, kept distinct so an observed subtotal is never
  // presented as a complete total:
  //   eligibleResponses       agent_response steps that could carry usage
  //   usageBearingResponses   subset that actually carried a usage object
  //   responsesWithMissingUsage  agent_response steps with no usage object
  //   usage.rows              measured usage rows (measured subtotal basis)
  const unmeasuredReads = reads.filter((r) => r.bytes === null).length;
  // Response coverage categories: eligible responses are agent_response steps
  // (the usage-bearing subset carries a usage object; responses without usage
  // are counted separately so their absence is never presented as zero usage).
  const eligibleResponses = agentResponseSteps;
  const readSummary = {
    readEvents: reads.length,
    fullReads: reads.filter((r) => r.access === 'full').length,
    excerptReads: reads.filter((r) => r.access === 'excerpt').length,
    unmeasuredReads,
    cumulative: null,
    unique: null,
    repeated: null,
    fullBytes: null,
    excerptBytes: null,
    distinctPaths: new Set(reads.map((r) => r.path)).size,
    rereadPathCalls: 0,
    classes: new Map(),
  };
  if (unmeasuredReads === 0) {
    let cumulative = 0;
    let fullBytes = 0;
    let excerptBytes = 0;
    const unitSeen = new Set();
    let unique = 0;
    const perPathReads = new Map();
    for (const r of reads) {
      cumulative += r.bytes;
      if (r.access === 'full') fullBytes += r.bytes;
      else excerptBytes += r.bytes;
      const unitKey = `${r.path}|${r.access}|${r.start ?? ''}|${r.end ?? ''}`;
      if (!unitSeen.has(unitKey)) { unitSeen.add(unitKey); unique += r.bytes; }
      perPathReads.set(r.path, (perPathReads.get(r.path) || 0) + 1);
      if (!readSummary.classes.has(r.className)) readSummary.classes.set(r.className, { reads: 0, full: 0, excerpt: 0, bytes: 0, unmeasured: 0 });
      const c = readSummary.classes.get(r.className);
      c.reads++; if (r.access === 'full') c.full++; else c.excerpt++; c.bytes += r.bytes;
    }
    readSummary.cumulative = cumulative;
    readSummary.unique = unique;
    readSummary.repeated = cumulative - unique;
    readSummary.fullBytes = fullBytes;
    readSummary.excerptBytes = excerptBytes;
    readSummary.rereadPathCalls = [...perPathReads.values()].reduce((a, c) => a + Math.max(0, c - 1), 0);
  } else {
    for (const r of reads) {
      if (!readSummary.classes.has(r.className)) readSummary.classes.set(r.className, { reads: 0, full: 0, excerpt: 0, bytes: 0, unmeasured: 0 });
      const c = readSummary.classes.get(r.className);
      c.reads++; if (r.access === 'full') c.full++; else c.excerpt++;
      if (r.bytes === null) c.unmeasured++; else c.bytes += r.bytes;
    }
  }
  return { label, model, cwd, usageRows: usage.rows, agentResponseSteps, eligibleResponses, usageBearingResponses, responsesWithMissingUsage, rejectedUsageValues, userInputEvents, tokenFields, usage, readSummary };
}

const OPTIONAL_NUM = (v) => (v === null || v === undefined ? 'UNMEASURED' : String(v));

function runSession(opts) {
  if ((!!opts.session) === (!!opts.sessionDir)) throw new CliError('BAD_ARGS', 'provide exactly one of --session <file> or --session-dir <dir>');
  let entries = [];
  if (opts.session) {
    const label = opts.label || path.basename(opts.session);
    entries.push({ file: opts.session, label });
  } else {
    let dirs;
    try { dirs = fs.readdirSync(opts.sessionDir, { withFileTypes: true }); } catch { throw new CliError('SESSION_DIR_UNREADABLE', `cannot read session directory: ${opts.sessionDir}`); }
    for (const d of dirs.filter((x) => x.isDirectory()).sort((a, b) => a.name.localeCompare(b.name))) {
      const f = path.join(opts.sessionDir, d.name, 'session.jsonl');
      if (fs.existsSync(f)) entries.push({ file: f, label: d.name });
    }
    if (!entries.length) throw new CliError('NO_SESSIONS', `no */session.jsonl below ${opts.sessionDir}`);
  }
  const results = entries.map((e) => parseSessionFile(e.file, (e.label || '').replace(/[|\s]+/g, '_')));
  for (const r of results) {
    emit(`SESSION|label=${r.label}|model=${r.model}|usage_rows=${r.usageRows}|agent_response_steps=${r.agentResponseSteps}|eligible_responses=${r.eligibleResponses}|usage_bearing_responses=${r.usageBearingResponses}|responses_missing_usage=${r.responsesWithMissingUsage}|user_input_events=${r.userInputEvents}|input_tokens=${OPTIONAL_NUM(r.tokenFields.input_tokens)}|output_tokens=${OPTIONAL_NUM(r.tokenFields.output_tokens)}|thinking_tokens=${OPTIONAL_NUM(r.tokenFields.thinking_tokens)}|cache_read_tokens=${OPTIONAL_NUM(r.tokenFields.cache_read_tokens)}|total_tokens_reported=${OPTIONAL_NUM(r.tokenFields.total_tokens)}|coverage_note=usage_rows_are_measured_subtotals_not_complete_totals|user_input_note=user-input-events-not-approval-interruptions`);
    if (r.usageRows === 0) emit(`SESSION_UNMEASURED|label=${r.label}|field=host_token_usage|status=not-measured|reason=no-agent-response-usage-events`);
    else {
      const missing = Object.entries(r.tokenFields).filter(([, v]) => v === null).map(([k]) => k);
      if (missing.length) emit(`SESSION_UNMEASURED|label=${r.label}|field=${missing.join(',')}|status=not-measured|reason=field-missing-in-some-agent-response-usage-events`);
      if (r.usageBearingResponses < r.eligibleResponses) emit(`SESSION_UNMEASURED|label=${r.label}|field=host_token_usage_completeness|status=not-measured|reason=${r.responsesWithMissingUsage}-of-${r.eligibleResponses}-eligible-responses-carried-no-usage-object-observed-subtotal-is-not-a-complete-total`);
    }
    const rs = r.readSummary;
    const bytesField = (v) => (v === null ? 'UNMEASURED' : String(v));
    emit(`SESSION_READS|label=${r.label}|read_events=${rs.readEvents}|full_file_reads=${rs.fullReads}|excerpt_reads=${rs.excerptReads}|full_file_bytes=${bytesField(rs.fullBytes)}|excerpt_bytes=${bytesField(rs.excerptBytes)}|cumulative_read_bytes=${bytesField(rs.cumulative)}|unique_read_bytes=${bytesField(rs.unique)}|repeated_read_bytes=${bytesField(rs.repeated)}|distinct_paths=${rs.distinctPaths}|reread_path_calls=${rs.rereadPathCalls}|unmeasured_reads=${rs.unmeasuredReads}|unique_bytes_definition=exact-read-unit-uniqueness-sum-distinct-path-access-start-end-units-not-content-union`);
    if (rs.unmeasuredReads > 0) emit(`SESSION_UNMEASURED|label=${r.label}|field=read_bytes|status=not-measured|reason=${rs.unmeasuredReads} read_file events lacked parseable line/byte counts`);
    for (const cls of ['workflow', 'protocol', 'template', 'task-record', 'spec', 'state', 'project', 'docs', 'source-or-other']) {
      const c = rs.classes.get(cls);
      if (!c) continue;
      emit(`SESSION_READ_CLASS|label=${r.label}|class=${cls}|reads=${c.reads}|full_reads=${c.full}|excerpt_reads=${c.excerpt}|bytes=${rs.unmeasuredReads === 0 ? c.bytes : 'UNMEASURED'}|unmeasured_reads=${c.unmeasured}`);
    }
  }
  const agg = { sessions: results.length, usageRows: 0, eligible: 0, bearing: 0, missingUsage: 0, input: 0, output: 0, thinking: 0, cache: 0, total: 0, reads: 0, cumulative: 0, unique: 0, repeated: 0, unmeasuredSessions: 0 };
  let tokenUnmeasured = false;
  let readUnmeasured = false;
  let measuredReadSessions = 0, measuredCumulative = 0, measuredUnique = 0, measuredRepeated = 0;
  for (const r of results) {
    agg.usageRows += r.usageRows;
    agg.eligible += r.eligibleResponses;
    agg.bearing += r.usageBearingResponses;
    agg.missingUsage += r.responsesWithMissingUsage;
    if (r.usageRows === 0 || Object.values(r.tokenFields).some((v) => v === null)) tokenUnmeasured = true;
    if (r.tokenFields.input_tokens !== null) agg.input += r.tokenFields.input_tokens;
    if (r.tokenFields.output_tokens !== null) agg.output += r.tokenFields.output_tokens;
    if (r.tokenFields.thinking_tokens !== null) agg.thinking += r.tokenFields.thinking_tokens;
    if (r.tokenFields.cache_read_tokens !== null) agg.cache += r.tokenFields.cache_read_tokens;
    if (r.tokenFields.total_tokens !== null) agg.total += r.tokenFields.total_tokens;
    agg.reads += r.readSummary.readEvents;
    if (r.readSummary.unmeasuredReads > 0) readUnmeasured = true;
    if (r.readSummary.cumulative !== null) {
      agg.cumulative += r.readSummary.cumulative;
      agg.unique += r.readSummary.unique;
      agg.repeated += r.readSummary.repeated;
      measuredReadSessions++;
      measuredCumulative += r.readSummary.cumulative;
      measuredUnique += r.readSummary.unique;
      measuredRepeated += r.readSummary.repeated;
    }
    if ((r.usageRows === 0 || Object.values(r.tokenFields).some((v) => v === null)) || r.readSummary.unmeasuredReads > 0) agg.unmeasuredSessions++;
  }
  // Aggregate usage-coverage categories. A session counts toward a category
  // only by its own observed evidence; an incomplete session is never reported
  // as fully measured, and measured subtotals are preserved without
  // fabricating missing token values.
  //   complete sessions     every eligible response carried usage AND every
  //                         usage row carried all five token fields
  //   partial sessions      some usage observed but coverage incomplete
  //   absent sessions       zero usage-bearing responses, regardless of how
  //                         many eligible responses existed
  let completeUsageSessions = 0;
  let partialUsageSessions = 0;
  let absentUsageSessions = 0;
  for (const r of results) {
    if (r.usageBearingResponses === 0) absentUsageSessions++;
    else if (r.usageBearingResponses === r.eligibleResponses && Object.values(r.tokenFields).every((v) => v !== null)) completeUsageSessions++;
    else partialUsageSessions++;
  }
  const usageCoverage = completeUsageSessions === results.length ? 'complete' : (absentUsageSessions === results.length ? 'absent' : 'partial');
  emit(`USAGE_COVERAGE_AGGREGATE|sessions=${agg.sessions}|complete_usage_sessions=${completeUsageSessions}|partial_usage_sessions=${partialUsageSessions}|absent_usage_sessions=${absentUsageSessions}|eligible_responses=${agg.eligible}|usage_bearing_responses=${agg.bearing}|responses_missing_usage=${agg.missingUsage}|coverage=${usageCoverage}|subtotal_note=observed-usage-rows-are-measured-subtotals-not-complete-totals-when-coverage-is-partial-or-absent`);
  emit(`OBSERVED_AGGREGATE|sessions=${agg.sessions}|usage_rows=${agg.usageRows}|eligible_responses=${agg.eligible}|usage_bearing_responses=${agg.bearing}|responses_missing_usage=${agg.missingUsage}|complete_usage_sessions=${completeUsageSessions}|partial_usage_sessions=${partialUsageSessions}|absent_usage_sessions=${absentUsageSessions}|usage_coverage=${usageCoverage}|input_tokens=${tokenUnmeasured ? 'UNMEASURED' : agg.input}|output_tokens=${tokenUnmeasured ? 'UNMEASURED' : agg.output}|thinking_tokens=${tokenUnmeasured ? 'UNMEASURED' : agg.thinking}|cache_read_tokens=${tokenUnmeasured ? 'UNMEASURED' : agg.cache}|total_tokens_reported=${tokenUnmeasured ? 'UNMEASURED' : agg.total}|read_events=${agg.reads}|cumulative_read_bytes=${readUnmeasured ? 'UNMEASURED' : agg.cumulative}|unique_read_bytes=${readUnmeasured ? 'UNMEASURED' : agg.unique}|repeated_read_bytes=${readUnmeasured ? 'UNMEASURED' : agg.repeated}|measured_read_sessions=${measuredReadSessions}|measured_sessions_cumulative_read_bytes=${measuredCumulative}|measured_sessions_unique_read_bytes=${measuredUnique}|measured_sessions_repeated_read_bytes=${measuredRepeated}|unmeasured_sessions=${agg.unmeasuredSessions}|note=historical-fixture-captures-are-not-W2.1b-real-work-baseline`);
  if (opts.strict) emit('STRICT|scope=session|status=PASS|mode=structural|note=session telemetry has no pinned constants');
}

function main() {
  let opts;
  try {
    opts = parseArgs(process.argv.slice(2));
    if (opts.mode === 'corpus') runCorpus(opts);
    else if (opts.mode === 'lifecycle') runLifecycle(opts);
    else if (opts.mode === 'read-chain') runReadChain(opts);
    else if (opts.mode === 'session') runSession(opts);
  } catch (err) {
    if (err instanceof CliError) fail(err.code, err.message);
    fail('UNEXPECTED', err && err.stack ? err.stack.split('\n')[0] : String(err));
  }
}

main();

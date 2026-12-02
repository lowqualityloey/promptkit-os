#!/usr/bin/env node
// PromptKit OS - workflow invocation-class validator (issue #857).
//
// This module is the single implementation. scripts/validate-workflow-invocation.sh
// and scripts/validate-workflow-invocation.ps1 are thin forwarders, so the Bash and
// PowerShell front doors cannot drift apart.
//
// The manifest scripts/workflow-invocation-classes.txt is the single source of truth
// for which workflows a model may select on its own. This validator proves the
// manifest and the workflows/ directory agree in both directions: every workflow is
// classified, and every row resolves to a real workflow. It also rejects a class
// token outside the two defined values, because an unrecognized class would silently
// become "model-invocable" in every consumer that reads the file.
//
// Contract: exit 0 every check passed / exit 1 drift - an unclassified workflow, an
// orphan row, or an out-of-order manifest / exit 2 the validator could not decide -
// bad arguments, a missing root, a missing manifest, a malformed row, or an
// unexpected failure. Callers MUST treat 2 as blocking.
//
// stdout is one "invocation-manifest|<check>|<STATUS>|<detail>" line per check, then
// a final "invocation-manifest|result|<STATUS>" line. No writes, no network, no
// prompts, no clock or environment dependence.

import fs from 'node:fs';
import path from 'node:path';

const EXIT_PASS = 0;
const EXIT_VIOLATION = 1;
const EXIT_ERROR = 2;

const MANIFEST_REL = path.join('scripts', 'workflow-invocation-classes.txt');
const WORKFLOWS_REL = 'workflows';
const USER_ONLY = 'user-only';
const MODEL_INVOCABLE = 'model-invocable';
const CLASSES = [USER_ONLY, MODEL_INVOCABLE];

const USAGE = [
  'Usage: validate-workflow-invocation.mjs [--root <dir>]',
  '',
  'Validate scripts/workflow-invocation-classes.txt against workflows/*.md.',
  'Prints one invocation-manifest|<check>|<STATUS>|<detail> line per check and a',
  'final invocation-manifest|result|<STATUS> line.',
  '',
  'Exit codes: 0 pass, 1 drift, 2 error (treat 2 as blocking).',
  '',
  'Options:',
  '  --root <dir>   project root to inspect (default: the current directory)',
  '  -h, --help     show this help',
].join('\n');

function emit(check, status, detail) {
  process.stdout.write('invocation-manifest|' + check + '|' + status + '|' + detail + '\n');
}

function fail(message) {
  emit('result', 'ERROR', message);
  process.stderr.write('validate-workflow-invocation: ' + message + '\n');
  return EXIT_ERROR;
}

function readText(file) {
  try {
    return fs.readFileSync(file, 'utf8');
  } catch (err) {
    return null;
  }
}

function isDir(target) {
  try {
    return fs.statSync(target).isDirectory();
  } catch (err) {
    return false;
  }
}

// Parses the manifest into rows. A malformed row is an error, not a violation:
// the file cannot be interpreted, so no downstream consumer can be trusted.
function parseManifest(text) {
  const rows = [];
  const problems = [];
  const seen = new Map();
  const lines = text.split('\n');
  for (let index = 0; index < lines.length; index += 1) {
    const raw = lines[index];
    const line = raw.trim();
    if (line === '' || line.startsWith('#')) continue;
    const parts = line.split('|');
    if (parts.length !== 2) {
      problems.push('line ' + (index + 1) + ': expected <workflow>|<class>, got "' + line + '"');
      continue;
    }
    const name = parts[0].trim();
    const klass = parts[1].trim();
    if (name === '') {
      problems.push('line ' + (index + 1) + ': empty workflow name');
      continue;
    }
    if (name.includes('/') || name.includes('\\') || name.includes('..')) {
      problems.push('line ' + (index + 1) + ': workflow name must be a bare file stem, got "' + name + '"');
      continue;
    }
    if (!CLASSES.includes(klass)) {
      problems.push('line ' + (index + 1) + ': unknown class "' + klass + '" (expected ' + CLASSES.join(' or ') + ')');
      continue;
    }
    if (seen.has(name)) {
      problems.push('line ' + (index + 1) + ': duplicate row for "' + name + '" (first at line ' + seen.get(name) + ')');
      continue;
    }
    seen.set(name, index + 1);
    rows.push({ name: name, klass: klass, line: index + 1 });
  }
  return { rows: rows, problems: problems };
}

function listWorkflows(root) {
  const dir = path.join(root, WORKFLOWS_REL);
  const entries = fs.readdirSync(dir, { withFileTypes: true });
  const names = [];
  for (const entry of entries) {
    if (!entry.name.endsWith('.md')) continue;
    if (!entry.isFile()) continue;
    names.push(entry.name.slice(0, -3));
  }
  names.sort();
  return names;
}

function main(argv) {
  let root = process.cwd();
  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index];
    if (arg === '--help' || arg === '-h') {
      process.stdout.write(USAGE + '\n');
      return EXIT_PASS;
    }
    if (arg === '--root' || arg === '-Root' || arg === '-root') {
      index += 1;
      if (index >= argv.length) return fail('--root requires a directory');
      root = argv[index];
      continue;
    }
    const inline = /^(?:--root=|-Root=|-root=)(.*)$/.exec(arg);
    if (inline !== null) {
      root = inline[1];
      continue;
    }
    return fail('unknown argument: ' + arg);
  }

  let resolved;
  try {
    resolved = fs.realpathSync(root);
  } catch (err) {
    return fail('root not found: ' + root);
  }
  if (!isDir(resolved)) return fail('root is not a directory: ' + root);

  const manifestPath = path.join(resolved, MANIFEST_REL);
  const manifestText = readText(manifestPath);
  if (manifestText === null) return fail('missing manifest: ' + MANIFEST_REL);

  const workflowsDir = path.join(resolved, WORKFLOWS_REL);
  if (!isDir(workflowsDir)) return fail('missing workflows directory: ' + WORKFLOWS_REL);

  const parsed = parseManifest(manifestText);
  if (parsed.problems.length > 0) {
    for (const problem of parsed.problems) emit('manifest', 'ERROR', problem);
    return fail('manifest is malformed (' + parsed.problems.length + ' problem(s))');
  }

  const rows = parsed.rows;
  const userOnly = rows.filter((row) => row.klass === USER_ONLY).length;
  const modelInvocable = rows.filter((row) => row.klass === MODEL_INVOCABLE).length;
  emit('manifest', 'PASS', rows.length + ' rows (' + userOnly + ' ' + USER_ONLY + ', ' + modelInvocable + ' ' + MODEL_INVOCABLE + ')');

  const workflows = listWorkflows(resolved);
  emit('workflows', 'PASS', workflows.length + ' workflow files');

  let violations = 0;

  const classified = new Set(rows.map((row) => row.name));
  const unclassified = workflows.filter((name) => !classified.has(name));
  if (unclassified.length === 0) {
    emit('unclassified', 'PASS', 'every workflow is classified');
  } else {
    violations += 1;
    emit('unclassified', 'VIOLATION', unclassified.join(', '));
  }

  const present = new Set(workflows);
  const orphans = rows.filter((row) => !present.has(row.name)).map((row) => row.name + ' (line ' + row.line + ')');
  if (orphans.length === 0) {
    emit('orphan', 'PASS', 'every manifest row resolves to a workflow');
  } else {
    violations += 1;
    emit('orphan', 'VIOLATION', orphans.join(', '));
  }

  // Determinism: each class block must ascend in LC_ALL=C order so a re-run and a
  // diff are stable. JavaScript's default string sort is UTF-16 code-unit order,
  // which matches byte order for the ASCII workflow names this file allows.
  const orderProblems = [];
  for (const klass of CLASSES) {
    const names = rows.filter((row) => row.klass === klass).map((row) => row.name);
    for (let index = 1; index < names.length; index += 1) {
      if (names[index - 1] > names[index]) {
        orderProblems.push(klass + ': "' + names[index - 1] + '" before "' + names[index] + '"');
      }
    }
  }
  if (orderProblems.length === 0) {
    emit('order', 'PASS', 'rows ascend in LC_ALL=C order within each class');
  } else {
    violations += 1;
    emit('order', 'VIOLATION', orderProblems.join('; '));
  }

  emit('result', violations === 0 ? 'PASS' : 'VIOLATION', violations === 0 ? 'manifest and workflows agree' : violations + ' check(s) failed');
  return violations === 0 ? EXIT_PASS : EXIT_VIOLATION;
}

let code = EXIT_ERROR;
try {
  code = main(process.argv.slice(2));
} catch (err) {
  const message = err && err.message ? err.message : String(err);
  code = fail('unexpected failure: ' + message);
}
process.exitCode = code;

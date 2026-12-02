#!/usr/bin/env node
// PromptKit OS - consumer enforcement entry point (T2 pilot, issue #856).
//
// This module is the single implementation of the consumer governance checks.
// scripts/check-consumer-enforcement.sh and scripts/check-consumer-enforcement.ps1
// are thin forwarders, so there is no second copy to drift - the same rule
// scripts/render-capture-transcript.mjs follows for its twins.
//
// Contract, frozen at T2 (docs/specs/2026-11-26-spec-ecosystem-enforcement-packs.md
// section 4, ruling D1):
//   exit 0  every check passed
//   exit 1  at least one violation
//   exit 2  the checker could not decide - bad arguments, a missing root, an
//           unreadable input, or an unexpected failure. Callers MUST treat 2 as
//           blocking; docs/ENFORCEMENT.md section 5a sets the precedent with
//           "|| exit 1" on the installed line.
//   stdout  one "KEY|VALUE" line per check, then a final "result|..." line
//   no writes, no network, no prompts, no clock or environment dependence
//
// The checks are consumer-applicable governance only. They inspect the project
// the kit is installed into and never the kit's own repository gates, which stay
// Tier 1 and are not a consumer surface.

import fs from 'node:fs';
import path from 'node:path';

const EXIT_PASS = 0;
const EXIT_VIOLATION = 1;
const EXIT_ERROR = 2;

const START = '<!-- PROMPTKIT_START -->';
const END = '<!-- PROMPTKIT_END -->';

// The host files init.sh writes a directive block into. A project needs the block
// in at least one of them; more than one is fine and common.
const HOST_FILES = [
  'AGENTS.md',
  'CLAUDE.md',
  '.cursorrules',
  '.windsurfrules',
  '.clinerules',
  '.traerules',
  '.github/copilot-instructions.md',
  'CONVENTIONS.md',
];

const PROFILES = ['lite', 'balanced', 'turbo'];
const ATTRIBUTION_VALUES = ['off', 'host-default'];

// The engine surface a consumer install must carry for the directive, the
// workflows and the protocols to resolve. The courier installs it under
// .promptkit/; an in-repo install keeps it at the project root.
const ENGINE_REQUIRED = [
  'PROMPTKIT.md',
  'templates/agent-directive-template.md',
  'workflows',
  'protocols',
];

const USAGE = [
  'Usage: check-consumer-enforcement.mjs [--root <dir>]',
  '',
  'Read-only consumer governance checks. Prints one KEY|VALUE line per check',
  'and a final result|PASS, result|VIOLATION or result|ERROR line.',
  '',
  'Exit codes: 0 pass, 1 violation, 2 error (treat 2 as blocking).',
  '',
  'Options:',
  '  --root <dir>   project root to inspect (default: the current directory)',
  '  -h, --help     show this help',
].join('\n');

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

function countOccurrences(text, needle) {
  let count = 0;
  let at = text.indexOf(needle);
  while (at !== -1) {
    count += 1;
    at = text.indexOf(needle, at + needle.length);
  }
  return count;
}

// Last declaration wins, matching how PROMPTKIT.md documents its own keys.
function preference(text, key) {
  if (typeof text !== 'string') return null;
  const re = new RegExp('^' + key + ':[ \\t]*(\\S+)');
  let value = null;
  for (const raw of text.split('\n')) {
    const match = re.exec(raw.replace(/\r$/, ''));
    if (match) value = match[1];
  }
  return value;
}

function stateGuard(text) {
  if (typeof text !== 'string') return null;
  let line = null;
  for (const raw of text.split('\n')) {
    const bare = raw.replace(/\r$/, '');
    if (/^state-guard:/.test(bare)) line = bare;
  }
  if (line === null) return null;
  const out = {};
  for (const part of line.split(/\s+/)) {
    const match = /^([a-z]+)=(\d+)$/.exec(part);
    if (match) out[match[1]] = Number(match[2]);
  }
  return out;
}

function checkDirective(root) {
  const found = [];
  const malformed = [];
  for (const rel of HOST_FILES) {
    const text = readText(path.join(root, rel));
    if (text === null) continue;
    const starts = countOccurrences(text, START);
    const ends = countOccurrences(text, END);
    if (starts === 0 && ends === 0) continue;
    if (starts === 1 && ends === 1 && text.indexOf(START) < text.indexOf(END)) {
      found.push(rel);
    } else {
      malformed.push(rel + ' (start=' + starts + ' end=' + ends + ')');
    }
  }
  if (malformed.length > 0) {
    return { status: 'VIOLATION', detail: 'malformed managed block in ' + malformed.join(', ') };
  }
  if (found.length === 0) {
    return { status: 'VIOLATION', detail: 'no managed directive block in any host file' };
  }
  return { status: 'PASS', detail: found.join(', ') };
}

function checkProfile(root) {
  const text = readText(path.join(root, 'PROMPTKIT.md'));
  if (text === null) return { status: 'VIOLATION', detail: 'PROMPTKIT.md is missing' };
  const value = preference(text, 'profile');
  if (value === null) return { status: 'VIOLATION', detail: 'PROMPTKIT.md declares no profile line' };
  if (PROFILES.indexOf(value) === -1) {
    return { status: 'VIOLATION', detail: 'profile ' + value + ' is not one of ' + PROFILES.join('|') };
  }
  return { status: 'PASS', detail: value };
}

function checkEngine(root) {
  const engineRel = isDir(path.join(root, '.promptkit')) ? '.promptkit' : '.';
  const engineDir = engineRel === '.' ? root : path.join(root, '.promptkit');
  const missing = ENGINE_REQUIRED.filter((rel) => !fs.existsSync(path.join(engineDir, rel)));
  if (missing.length > 0) {
    return { status: 'VIOLATION', detail: engineRel + ' is missing ' + missing.join(', ') };
  }
  return { status: 'PASS', detail: engineRel };
}

function checkState(root) {
  const file = path.join(root, 'docs', 'STATE.md');
  let stat;
  try {
    stat = fs.statSync(file);
  } catch (err) {
    return { status: 'VIOLATION', detail: 'docs/STATE.md is missing' };
  }
  const text = readText(file);
  if (text === null) return { status: 'VIOLATION', detail: 'docs/STATE.md is unreadable' };
  const newlines = (text.match(/\n/g) || []).length;
  const lines = text === '' ? 0 : newlines + (text.endsWith('\n') ? 0 : 1);
  const tokens = Math.floor((stat.size + 2) / 4);
  const guard = stateGuard(readText(path.join(root, 'PROMPTKIT.md')) || '');
  const detail = 'lines=' + lines + ' tokens=' + tokens;
  if (guard === null) return { status: 'PASS', detail: detail + ' (no state-guard declared)' };
  if (typeof guard.lines === 'number' && lines > guard.lines) {
    return { status: 'VIOLATION', detail: detail + ' exceeds state-guard lines=' + guard.lines };
  }
  if (typeof guard.tokens === 'number' && tokens > guard.tokens) {
    return { status: 'VIOLATION', detail: detail + ' exceeds state-guard tokens=' + guard.tokens };
  }
  return { status: 'PASS', detail: detail };
}

function checkAttribution(root) {
  const text = readText(path.join(root, 'PROMPTKIT.md'));
  if (text === null) return { status: 'PASS', detail: 'host-default (no PROMPTKIT.md)' };
  const value = preference(text, 'ai-attribution');
  if (value === null) return { status: 'PASS', detail: 'host-default (undeclared)' };
  if (ATTRIBUTION_VALUES.indexOf(value) === -1) {
    return {
      status: 'VIOLATION',
      detail: 'ai-attribution ' + value + ' is not one of ' + ATTRIBUTION_VALUES.join('|'),
    };
  }
  return { status: 'PASS', detail: value };
}

const CHECKS = [
  ['directive', checkDirective],
  ['profile', checkProfile],
  ['engine', checkEngine],
  ['state', checkState],
  ['attribution', checkAttribution],
];

function fail(message) {
  process.stdout.write('result|ERROR ' + message + '\n');
  process.stderr.write('check-consumer-enforcement: ' + message + '\n');
  return EXIT_ERROR;
}

function main(argv) {
  let root = process.cwd();
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === '--help' || arg === '-h') {
      process.stdout.write(USAGE + '\n');
      return EXIT_PASS;
    }
    // Both spellings are accepted so the PowerShell front door can forward
    // -Root unchanged while the Bash front door forwards --root.
    if (arg === '--root' || arg === '-Root' || arg === '-root') {
      const value = argv[i + 1];
      if (!value) return fail(arg + ' requires a directory');
      root = value;
      i += 1;
      continue;
    }
    const inline = /^(?:--root=|-Root=|-root=)(.*)$/.exec(arg);
    if (inline) {
      root = inline[1];
      if (!root) return fail('--root requires a directory');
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

  let violations = 0;
  for (const entry of CHECKS) {
    const key = entry[0];
    const fn = entry[1];
    let outcome;
    try {
      outcome = fn(resolved);
    } catch (err) {
      const message = err && err.message ? err.message : String(err);
      return fail(key + ' check failed: ' + message);
    }
    if (outcome.status !== 'PASS') violations += 1;
    process.stdout.write(key + '|' + outcome.status + ' ' + outcome.detail + '\n');
  }
  process.stdout.write('result|' + (violations === 0 ? 'PASS' : 'VIOLATION') + '\n');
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

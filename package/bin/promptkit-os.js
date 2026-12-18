#!/usr/bin/env node
// PromptKit OS installer courier.
//
// This package is a delivery vehicle, not a second implementation. It fetches the
// GitHub release tarball that matches its own package version, extracts it into
// ./.promptkit/, and executes the canonical init.sh (POSIX) or init.ps1 (Windows).
// All installation logic lives in the fetched repository; nothing is reimplemented here.
//
// Issue #901: after the downloaded tarball passes the SHA-256 pin check, the
// courier writes an installer-owned identity record at .promptkit/engine.json
// (atomically: temp file in the same directory, then rename). The record proves
// archive provenance only: it names the exact release tarball that was installed.
// It does NOT prove that the files currently on disk inside .promptkit/ are
// unmodified; doctor states that installed-tree drift is unmeasured. pk:doctor
// therefore never uses this record as a tree-integrity digest.

"use strict";

const { spawnSync } = require("node:child_process");
const crypto = require("node:crypto");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");

const PKG = require("../package.json");
const REPO = "lowqualityloey/promptkit-os";
const KIT_DIR = ".promptkit";

// Pinned SHA-256 (hex) of the GitHub release tarball per courier version.
// This lives here — not in a sidecar file — because release-npm.yml enforces an
// npm-pack allowlist of exactly { package.json, README.md, bin/promptkit-os.js };
// a sidecar would either be excluded from the published package (useless) or
// require a workflow change to allowlist.
//
// Release pins are inserted and checked by the repository release workflow after
// it checks out the tag and before npm publication. Do not mint pins by hand. A
// missing or invalid own-version pin fails closed before download. An explicitly
// supplied PROMPTKIT_TARBALL_SHA256 overrides the map as an operator-controlled
// trust input for testing or archive rotation.
//
// CAVEAT: these digests pin GitHub's *generated* archive for a tag. That archive
// is reproducible today (verified by double download when each pin was minted)
// but is not contractually immutable — a future GitHub-side change to archive
// generation would change the bytes and make this pin reject an untampered
// download. On mismatch, confirm the release tag and the release evidence
// record before treating it as tampering; rotate with PROMPTKIT_TARBALL_SHA256.
const TARBALL_SHA256_BY_VERSION = {
  "1.10.1": "1e55459914a1c46aa71df8f9cb8ce4c9ff37d1c02d67f70e5607b3bfd4f48d4b",
  "1.11.0": "6503fdfcde286055b8c053aa0ffa8bdf244cf77df3321cccd6a8d8f780195ade",
  // Historical pins for the published v2.x cohort, recovered from the npm courier
  // tarballs of each release and verified against the current GitHub tag archive
  // (sha256 + scripts/verify-release-archive.py --commit <tag>). They exist so an
  // explicitly requested older courier version still has an auditable pin instead
  // of failing closed with "no integrity pin".
  "2.0.0": "4fb5b9d85e0f19bfe333c361e00465705b60636a8026edd62c15c6f2d61cbf4b",
  "2.0.1": "6f3d667346bbc8cdc42e916fafcbde5dd0e42753398fe528609bf990ea35365b",
  "2.1.0": "44a8a25e16c7abf31b412b8129ecead8bf1f0d1e3c75deb7d1cb1059d1ba9b17",
  "2.2.0": "fbc1106938e0588a68566dea231a468d1915596746d103ddf19bfd861697475d",
  "2.3.0": "47242231bfb6fb677922a4bbce8fdf8fda32570275a4807c3f4d721a046bd01c",
  "2.4.0": "58a36d4a62222ef8a3136cd2bd5add0508885f9005e8766efaa09fc7dc308718",
  "2.5.0": "ee09bc0a83977ecaaf29ab8b3a699f84b0d0a0094d72bbbb363e2269a2d80a1a",
  // @pin-insert
};

const TX_VALID_TRANSITIONS = {
  INIT: new Set(["ENTERED"]),
  ENTERED: new Set(["PRE_MUTATION_CANCEL", "PRE_MUTATION_ABORT", "COMMIT_STARTED"]),
  COMMIT_STARTED: new Set(["COMMITTED", "ROLLBACK_CONFIRMED", "ROLLBACK_FAILED"]),
};

const TX_TERMINAL_STATES = new Set([
  "PRE_MUTATION_CANCEL",
  "PRE_MUTATION_ABORT",
  "COMMITTED",
  "ROLLBACK_CONFIRMED",
  "ROLLBACK_FAILED",
]);

function parseTxStatus(raw) {
  if (typeof raw !== "string") {
    return { kind: "UNKNOWN", states: [], terminal: null, reason: "non-string status payload" };
  }
  const lines = raw
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter((line) => line.length > 0);
  if (lines.length === 0) {
    return { kind: "MISSING", states: [], terminal: null, reason: "empty status file" };
  }
  let current = "INIT";
  for (const token of lines) {
    const allowed = TX_VALID_TRANSITIONS[current];
    if (!allowed || !allowed.has(token)) {
      return {
        kind: "UNKNOWN",
        states: lines,
        terminal: null,
        reason: `invalid transaction state transition: ${current} -> ${token}`,
      };
    }
    current = token;
  }
  if (!TX_TERMINAL_STATES.has(current)) {
    return {
      kind: "UNKNOWN",
      states: lines,
      terminal: null,
      reason: `non-terminal transaction state: ${current}`,
    };
  }
  return { kind: current, states: lines, terminal: current, reason: null };
}

function readTxStatus(statusFile) {
  try {
    const raw = fs.readFileSync(statusFile, "utf8");
    return parseTxStatus(raw);
  } catch (err) {
    return {
      kind: "UNKNOWN",
      states: [],
      terminal: null,
      reason: `unreadable status file: ${err && err.message ? err.message : String(err)}`,
    };
  }
}

function createTxStatusFile() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "promptkit-tx-"));
  const file = path.join(dir, "status.log");
  fs.writeFileSync(file, "", "utf8");
  return { dir, file };
}

function cleanupTxStatus(txInfo) {
  if (!txInfo || !txInfo.dir) return { ok: true };
  try {
    fs.rmSync(txInfo.dir, { recursive: true, force: true });
    return { ok: true };
  } catch (err) {
    return { ok: false, error: err && err.message ? err.message : String(err) };
  }
}

const PRELAUNCH_SPAWN_CODES = new Set([
  "ENOENT",
  "EACCES",
  "EPERM",
  "ENOEXEC",
  "ENOTDIR",
  "EISDIR",
  "ENAMETOOLONG",
]);

// Explicit precedence between installer exit status and PROMPTKIT_TX_STATUS_FILE.
// Distinguishes courier-detected pre-spawn failures from spawnSync() errors, and
// always pairs error codes with the actual transaction file before deciding.
// Missing handshake on exit 0 stays compatible with older release installers;
// contradictory, malformed, unreadable, non-terminal, or unclassified errors preserve recovery artifacts.
function decideRecoveryAction({ exitCode, signal, spawnError, preSpawnConfirmed = false, txKind }) {
  const exitDesc = exitCode !== null && exitCode !== undefined ? `exit ${exitCode}` : `signal ${signal || "unknown"}`;
  if (spawnError) {
    const code = spawnError && typeof spawnError.code === "string" ? spawnError.code : "";
    if (preSpawnConfirmed) {
      if (txKind === "MISSING") {
        return { action: "RESTORE_AND_FAIL", reason: "verified pre-spawn failure (installer never invoked)" };
      }
      return {
        action: "PRESERVE_UNCERTAIN",
        reason: `contradictory pre-spawn failure with unexpected handshake state ${txKind}`,
      };
    }
    if (code && PRELAUNCH_SPAWN_CODES.has(code)) {
      if (txKind === "MISSING") {
        return { action: "RESTORE_AND_FAIL", reason: `pre-execution installer launch failure (${code})` };
      }
      return {
        action: "PRESERVE_UNCERTAIN",
        reason: `contradictory launch error (${code}) with handshake state ${txKind}`,
      };
    }
    if (txKind === "PRE_MUTATION_ABORT" || txKind === "ROLLBACK_CONFIRMED") {
      return { action: "RESTORE_AND_FAIL", reason: `spawn error (${code || "unknown"}) after verified safe rollback (${txKind})` };
    }
    return {
      action: "PRESERVE_UNCERTAIN",
      reason: `unclassified spawn error (${code || "unknown"}) with handshake state ${txKind}`,
    };
  }
  if (exitCode === 0) {
    if (txKind === "COMMITTED") {
      return { action: "SUCCESS", reason: "confirmed committed transaction" };
    }
    if (txKind === "MISSING") {
      return { action: "SUCCESS_LEGACY", reason: "legacy installer exited 0 without transaction handshake" };
    }
    return {
      action: "PRESERVE_UNCERTAIN",
      reason: `contradictory success signal (exit 0 with handshake state ${txKind})`,
    };
  }
  if (exitCode === 130) {
    if (txKind === "PRE_MUTATION_CANCEL" || txKind === "ROLLBACK_CONFIRMED") {
      return { action: "RESTORE_AND_CANCEL", reason: `verified safe cancellation (${txKind})` };
    }
    return {
      action: "PRESERVE_UNCERTAIN",
      reason: `cancellation (exit 130) without verified rollback (handshake state ${txKind})`,
    };
  }
  if (txKind === "PRE_MUTATION_ABORT" || txKind === "ROLLBACK_CONFIRMED") {
    return { action: "RESTORE_AND_FAIL", reason: `verified safe failure (${txKind})` };
  }
  if (txKind === "COMMITTED") {
    return {
      action: "PRESERVE_UNCERTAIN",
      reason: `installer terminated (${exitDesc}) after recording COMMITTED (post-commit failure; consumer files already updated)`,
    };
  }
  return {
    action: "PRESERVE_UNCERTAIN",
    reason: `unverified rollback on ${exitDesc} (handshake state ${txKind})`,
  };
}

// Best-effort representative Windows preflight probe staged inside the target
// staging directory (same filesystem/UNC share, same unsigned script provenance,
// same `pwsh -NoProfile -File` policy context). Never passes -ExecutionPolicy Bypass.
function preflightInstaller(stagingDir, options = {}) {
  const platform = options.platform || process.platform;
  if (platform !== "win32") return { ok: true };
  const pwshBin = options.pwshBin || "pwsh";
  const probePath = path.join(stagingDir, `.promptkit-preflight-probe-${process.pid}-${Date.now()}.ps1`);
  let probeResult;
  try {
    fs.writeFileSync(probePath, 'Write-Output "PROMPTKIT_PREFLIGHT_OK"\n', "utf8");
    const res = spawnSync(pwshBin, ["-NoProfile", "-File", probePath], {
      stdio: ["ignore", "pipe", "pipe"],
      encoding: "utf8",
    });
    if (res.error) {
      const hint = res.error.code === "ENOENT"
        ? "pwsh not found — PowerShell 7 is required on Windows (aka.ms/powershell); or install via native WSL/Linux Node.js (not Windows node.exe inside Git Bash/WSL)"
        : res.error.message;
      probeResult = { ok: false, spawnError: res.error, policyRejected: false, detail: hint };
    } else {
      const stdout = String(res.stdout || "");
      const stderr = String(res.stderr || "").trim();
      if (res.status === 0 && stdout.includes("PROMPTKIT_PREFLIGHT_OK")) {
        probeResult = { ok: true };
      } else {
        const policyRejected = /SecurityError|PSSecurityException|not digitally signed|running scripts is disabled|AuthorizationManager|Execution_Policies/i.test(stderr);
        probeResult = {
          ok: false,
          spawnError: null,
          policyRejected,
          status: res.status,
          detail: stderr || `pwsh preflight exited ${res.status ?? res.signal}`,
        };
      }
    }
  } finally {
    let cleanupErr = null;
    try {
      fs.rmSync(probePath, { force: true });
      if (fs.existsSync(probePath)) cleanupErr = "preflight probe file still present after removal";
    } catch (err) {
      cleanupErr = err && err.message ? err.message : String(err);
    }
    if (cleanupErr && probeResult && probeResult.ok) {
      probeResult = {
        ok: false,
        spawnError: null,
        policyRejected: false,
        detail: `failed to clean up preflight probe ${probePath}: ${cleanupErr}`,
      };
    }
  }
  return probeResult;
}

function pathExistsOrSymlink(p) {
  try {
    fs.lstatSync(p);
    return true;
  } catch (err) {
    if (err && err.code === "ENOENT") return false;
    return true;
  }
}

function verifyBackupStructure(sourceRoot, backupRoot) {
  const srcRootStat = fs.lstatSync(sourceRoot);
  const bkpRootStat = fs.lstatSync(backupRoot);
  if (!srcRootStat.isDirectory() || !bkpRootStat.isDirectory()) {
    throw new Error("backup root is not a plain directory");
  }
  const stack = [""];
  while (stack.length > 0) {
    const relDir = stack.pop();
    const srcDir = relDir ? path.join(sourceRoot, relDir) : sourceRoot;
    const bkpDir = relDir ? path.join(backupRoot, relDir) : backupRoot;
    const srcNames = fs.readdirSync(srcDir).sort();
    const bkpNames = fs.readdirSync(bkpDir).sort();
    if (srcNames.length !== bkpNames.length) {
      throw new Error(`backup entry count mismatch in ${relDir || "."} (${bkpNames.length} vs ${srcNames.length})`);
    }
    for (let i = 0; i < srcNames.length; i++) {
      if (srcNames[i] !== bkpNames[i]) {
        throw new Error(`backup entry mismatch in ${relDir || "."} (${bkpNames[i]} vs ${srcNames[i]})`);
      }
      const name = srcNames[i];
      const relEntry = relDir ? path.join(relDir, name) : name;
      const srcPath = path.join(sourceRoot, relEntry);
      const bkpPath = path.join(backupRoot, relEntry);
      const srcStat = fs.lstatSync(srcPath);
      const bkpStat = fs.lstatSync(bkpPath);
      if (srcStat.isSymbolicLink()) {
        if (!bkpStat.isSymbolicLink()) {
          throw new Error(`backup entry type mismatch at ${relEntry} (expected symlink)`);
        }
        const srcTarget = fs.readlinkSync(srcPath);
        const bkpTarget = fs.readlinkSync(bkpPath);
        if (srcTarget !== bkpTarget) {
          throw new Error(`backup symlink target mismatch at ${relEntry}`);
        }
      } else if (srcStat.isDirectory()) {
        if (!bkpStat.isDirectory()) {
          throw new Error(`backup entry type mismatch at ${relEntry} (expected directory)`);
        }
        stack.push(relEntry);
      } else if (srcStat.isFile()) {
        if (!bkpStat.isFile()) {
          throw new Error(`backup entry type mismatch at ${relEntry} (expected regular file)`);
        }
        if (srcStat.size !== bkpStat.size) {
          throw new Error(`backup file size mismatch at ${relEntry} (${bkpStat.size} vs ${srcStat.size} bytes)`);
        }
      } else {
        throw new Error(`unsupported entry type at ${relEntry} during recursive structural verification`);
      }
    }
  }
}

function backupKitTree(dest, backupPath, mode) {
  if (mode !== "update" && mode !== "force") return null;
  if (pathExistsOrSymlink(backupPath)) {
    throw new Error(`failed to create ${mode === "force" ? "pre-overlay " : ""}backup at ${backupPath}: target path already exists (no changes were made to ${KIT_DIR}/)`);
  }
  if (mode === "update") {
    fs.renameSync(dest, backupPath);
    if (!fs.existsSync(backupPath)) {
      throw new Error(`backup verification failed: ${backupPath} missing after rename`);
    }
    return backupPath;
  }
  try {
    fs.cpSync(dest, backupPath, { recursive: true, verbatimSymlinks: true, force: false, errorOnExist: true });
    verifyBackupStructure(dest, backupPath);
  } catch (err) {
    try { fs.rmSync(backupPath, { recursive: true, force: true }); } catch (_) { /* best effort on newly created partial copy */ }
    throw new Error(`failed to create pre-overlay backup at ${backupPath}: ${err && err.message ? err.message : String(err)} (no changes were made to ${KIT_DIR}/)`);
  }
  return backupPath;
}

function cleanupBackupDirectory(backupPath, version) {
  if (!backupPath || !pathExistsOrSymlink(backupPath)) return { ok: true };
  try {
    fs.rmSync(backupPath, { recursive: true, force: true });
    if (pathExistsOrSymlink(backupPath)) {
      return {
        ok: false,
        error: `installation succeeded for v${version}, but backup directory ${backupPath} still exists after removal — delete ${backupPath} manually before committing`,
      };
    }
    return { ok: true };
  } catch (err) {
    return {
      ok: false,
      error: `installation succeeded for v${version}, but failed to remove backup directory ${backupPath}: ${err && err.message ? err.message : String(err)} — delete ${backupPath} manually before committing`,
    };
  }
}

function restoreKitTree(root, kitDir, backupPath, mode, options = {}) {
  if (mode === "fresh") {
    try {
      if (fs.existsSync(kitDir)) {
        fs.rmSync(kitDir, { recursive: true, force: true });
      }
      if (fs.existsSync(kitDir)) {
        return { ok: false, error: `${KIT_DIR}/ still exists after removal attempt` };
      }
      return { ok: true };
    } catch (err) {
      return { ok: false, error: err && err.message ? err.message : String(err) };
    }
  }
  if (!backupPath || !fs.existsSync(backupPath)) {
    return { ok: false, error: `backup directory missing: ${backupPath || "(none)"}` };
  }
  const failedSlot = options.failedSlot || path.join(root, `${KIT_DIR}-failed-${process.pid}-${Date.now()}`);
  if (pathExistsOrSymlink(failedSlot)) {
    return {
      ok: false,
      error: `temporary recovery destination ${failedSlot} already exists — refusing to overwrite; ${KIT_DIR}/ and backup left untouched`,
      preservedBackup: backupPath,
    };
  }
  let movedCurrent = false;
  try {
    if (pathExistsOrSymlink(kitDir)) {
      fs.renameSync(kitDir, failedSlot);
      movedCurrent = true;
    }
    fs.renameSync(backupPath, kitDir);
  } catch (err) {
    if (movedCurrent && !pathExistsOrSymlink(kitDir) && pathExistsOrSymlink(failedSlot)) {
      try { fs.renameSync(failedSlot, kitDir); } catch (_) { /* preserve both */ }
    }
    return {
      ok: false,
      error: err && err.message ? err.message : String(err),
      preservedBackup: backupPath,
    };
  }
  let cleanupWarning = null;
  if (movedCurrent && pathExistsOrSymlink(failedSlot)) {
    try {
      fs.rmSync(failedSlot, { recursive: true, force: true });
    } catch (err) {
      cleanupWarning = `restored ${KIT_DIR}/, but failed to remove temporary failed tree ${failedSlot}: ${err && err.message ? err.message : String(err)}`;
    }
  }
  return { ok: true, cleanupWarning };
}

function quoteShArg(value) {
  const s = String(value);
  if (/^[A-Za-z0-9_@%+=:,./-]+$/.test(s)) return s;
  return `'${s.replace(/'/g, `'\"'\"'`)}'`;
}

function quotePwshArg(value) {
  const s = String(value);
  if (/^[A-Za-z0-9_@%+=:,./\\-]+$/.test(s)) return s;
  return `'${s.replace(/'/g, "''")}'`;
}

function formatShellCommand(argv, shellKind = "sh") {
  const q = shellKind === "pwsh" ? quotePwshArg : quoteShArg;
  return argv.map((arg) => q(arg)).join(" ");
}

function die(msg) {
  process.stderr.write(`[promptkit-os] ${msg}\n`);
  process.exit(1);
}

function passthroughFlags(argv) {
  const known = new Set([
    "--lite",
    "--balanced",
    "--turbo",
    "--experimental",
    "--solo-fast",
    "--reconfigure",
    "-h",
    "--help",
  ]);
  const out = [];
  for (const arg of argv) {
    if (arg === "--force" || arg === "--update") continue; // courier-only flags, never forwarded to the installer
    if (known.has(arg) || arg.startsWith("--host=") || arg.startsWith("--add-host=") || arg.startsWith("--target=") || arg.startsWith("--tracking=")) {
      out.push(arg);
    } else if (!arg.startsWith("-")) {
      out.push(arg); // positional project root
    } else {
      die(`unknown flag '${arg}' — the courier forwards a fixed allowlist; run the installer directly for full flags (init.sh --help / init.ps1 --help)`);
    }
  }
  return out;
}

// Extracting a tarball over an existing tree is not idempotent the way the canonical
// git-submodule path is: it merges, leaving stale files behind and producing a franken
// state that mixes delivery doors. Refuse instead, and say exactly how to proceed —
// the correct update command depends on which door produced the existing install.
function assertInstallTargetIsClean(kitDir, force) {
  if (!fs.existsSync(kitDir)) return;
  const entries = fs.readdirSync(kitDir);
  if (entries.length === 0 || force) return;

  const isSubmoduleInstall = fs.existsSync(path.join(kitDir, ".git"));
  const update = isSubmoduleInstall
    ? "  git submodule update --remote --merge .promptkit && bash .promptkit/init.sh"
    : "  npx promptkit-os@latest --update";
  // An existing courier install has a supported in-place door: --update swaps the
  // kit tree with a retained sibling backup restored on verified failure, so the
  // recommendation must not be a hand-rolled rm -rf that leaves the project with
  // no install if the follow-up download fails.
  const updateIntro = isSubmoduleInstall
    ? "To update this git-submodule install:"
    : "To update this existing courier install in place (replaces stale files, retains backup until installer finishes):";

  die(
    `${KIT_DIR}/ already exists and is not empty.\n` +
      "            Refusing to overlay it — a tarball merge can leave stale files behind.\n" +
      `            ${updateIntro}\n` +
      update +
      "\n            To force an overlay anyway (not recommended), re-run with --force."
  );
}

function assertUpdatable(kitDir) {
  if (!fs.existsSync(kitDir)) {
    die(`no ${KIT_DIR}/ to update — run npx promptkit-os@latest without --update to make a fresh install`);
  }
  if (fs.existsSync(path.join(kitDir, ".git"))) {
    die(
      `${KIT_DIR}/ is a git-submodule install, not a courier install — update it in place:
` +
        "  git submodule update --remote --merge .promptkit && bash .promptkit/init.sh"
    );
  }
}

// The install door is a plain directory owned by the project root. lstat is
// deliberate: existsSync follows links, so a dangling .promptkit symlink would
// read as "absent" and a fresh install would be laid down through the link.
// --force would rmSync the link's target entries and --update would rename the
// link itself, so both doors are refused for anything that is not a real
// directory, and the resolved parent must still be the resolved project root.
function kitTargetKind(kitDir, root) {
  let stat;
  try {
    stat = fs.lstatSync(kitDir);
  } catch (err) {
    if (err.code === "ENOENT") return "absent";
    throw err;
  }
  if (stat.isSymbolicLink()) {
    die(`${KIT_DIR}/ is a symbolic link — refusing to install, overlay or update through it; nothing was changed. Remove the link and re-run.`);
  }
  if (!stat.isDirectory()) {
    die(`${KIT_DIR}/ exists but is not a directory — refusing to install, overlay or update through it; nothing was changed.`);
  }
  const canonicalRoot = fs.realpathSync(root);
  const canonicalParent = path.dirname(fs.realpathSync(kitDir));
  const same = process.platform === "win32"
    ? canonicalRoot.toLowerCase() === canonicalParent.toLowerCase()
    : canonicalRoot === canonicalParent;
  if (!same) {
    die(`${KIT_DIR}/ does not resolve inside the project root — refusing to install, overlay or update through it; nothing was changed.`);
  }
  return "directory";
}

function normalizeWinPathForCompare(p) {
  const s = String(p || "").trim().replace(/\//g, "\\");
  if (/^[A-Za-z]:\\*$/.test(s)) return `${s[0].toLowerCase()}:\\`;
  return s.replace(/\\+$/, "").toLowerCase();
}

function isWindowsSystemRoot(dir, env = process.env) {
  const target = normalizeWinPathForCompare(dir);
  if (!target) return false;
  const candidates = [env && env.SystemRoot, env && env.WINDIR, "C:\\Windows"]
    .filter((v) => typeof v === "string" && v.trim().length > 0)
    .map(normalizeWinPathForCompare);
  return candidates.includes(target);
}

function isFullyQualifiedWindowsPath(arg) {
  if (typeof arg !== "string" || !arg) return false;
  if (/^[A-Za-z]:[\\/]/.test(arg)) return true;
  if (/^(?:\\\\|\/\/)[^\\/\r\n]+[\\/][^\\/\r\n]+/.test(arg)) return true;
  return false;
}

function parseWslUncPath(rawInput) {
  if (typeof rawInput !== "string" || rawInput.length === 0) return null;
  if (/[\x00-\x1f\x7f]/.test(rawInput)) return null;
  if (rawInput !== rawInput.trim()) return null;

  const prefixMatch = /^(?:\\\\|\/\/)(.+)$/.exec(rawInput);
  if (!prefixMatch) return null;

  const parts = prefixMatch[1].split(/[\\/]/);
  if (parts.length < 3) return null;

  const hostLower = parts[0].toLowerCase();
  if (hostLower !== "wsl.localhost" && hostLower !== "wsl$") return null;

  const distro = parts[1];
  if (!distro || distro === "." || distro === ".." || distro !== distro.trim()) {
    return null;
  }

  const tail = parts.slice(2);
  if (tail.length > 0 && tail[tail.length - 1] === "") {
    tail.pop();
  }
  if (tail.length === 0) return null;

  for (const seg of tail) {
    if (!seg || seg === "." || seg === ".." || seg !== seg.trim()) {
      return null;
    }
  }

  return {
    distro,
    linuxPath: `/${tail.join("/")}`,
  };
}

function classifyInitCwd(rawInitCwd, statFn = fs.statSync) {
  if (typeof rawInitCwd !== "string" || !rawInitCwd.trim()) {
    return { kind: "absent", raw: null, rawInput: rawInitCwd === undefined ? null : rawInitCwd };
  }
  const trimmed = rawInitCwd.trim();
  if (!trimmed.startsWith("\\\\") && !trimmed.startsWith("//")) {
    return { kind: "non_unc", raw: trimmed, rawInput: rawInitCwd };
  }
  const winForm = trimmed.replace(/\//g, "\\");
  if (!/^\\\\[^\\]+\\[^\\]+/.test(winForm)) {
    return { kind: "malformed_unc", raw: trimmed, rawInput: rawInitCwd };
  }
  try {
    const st = statFn(trimmed);
    if (st && typeof st.isDirectory === "function" && st.isDirectory()) {
      return { kind: "unc_dir", raw: trimmed, rawInput: rawInitCwd };
    }
    return { kind: "unc_non_dir", raw: trimmed, rawInput: rawInitCwd };
  } catch (err) {
    const code = err && err.code ? err.code : "ERROR";
    if (code === "ENOENT" || code === "ENOTDIR") {
      return { kind: "missing_unc", raw: trimmed, rawInput: rawInitCwd, code };
    }
    return { kind: "inaccessible_unc", raw: trimmed, rawInput: rawInitCwd, code };
  }
}

function formatWslRecoveryLine({ prefix, version, flagsAll = [], wslTarget }) {
  const targetArg = wslTarget ? wslTarget.linuxPath : "<wsl-linux-project-path>";
  const wslCmd = formatShellCommand(["npx", `promptkit-os@${version}`, ...flagsAll, targetArg], "sh");
  if (wslTarget) {
    const escapedDistro = wslTarget.distro.replace(/[\r\n]/g, "");
    return `${prefix} (distro '${escapedDistro}', recommended), run inside WSL via native WSL/Linux Node.js & npm: ${wslCmd}`;
  }
  return `${prefix} (recommended), run via native WSL/Linux Node.js & npm: ${wslCmd}`;
}

function formatPreflightFailure({ version, modeFlags = [], forwardedFlags = [], root, rawTargetInput, detail, policyRejected }) {
  const flagsAll = [...modeFlags, ...forwardedFlags];
  const candidate = rawTargetInput !== undefined ? rawTargetInput : root;
  const wslTarget = parseWslUncPath(candidate);
  const wslLine = wslTarget
    ? `              1) For WSL distro '${wslTarget.distro}', run inside WSL via native WSL/Linux Node.js & npm (not Windows node.exe inside Git Bash/WSL): ${formatShellCommand(["npx", `promptkit-os@${version}`, ...flagsAll, wslTarget.linuxPath], "sh")}`
    : `              1) Run via native WSL/Linux Node.js & npm (not Windows node.exe inside Git Bash/WSL): ${formatShellCommand(["npx", `promptkit-os@${version}`, ...flagsAll, "<wsl-linux-project-path>"], "sh")}`;
  const policyNote = policyRejected
    ? "PowerShell execution policy rejected running an unsigned script from this project path (common on UNC/network shares under RemoteSigned). PromptKit never silently bypasses execution policy."
    : "PowerShell preflight check failed before modifying any files.";
  return (
    `${policyNote}\n` +
    `            Detail: ${detail}\n` +
    `            No changes were made to ${KIT_DIR}/ or your project files.\n` +
    `            To perform the intended v${version} installation:\n` +
    `${wslLine}\n` +
    `              2) Or install into a local directory (a mapped drive may still inherit zone/execution policy depending on host settings)\n` +
    `              3) Or, if switching manually to a git-submodule workflow, manage .promptkit via git submodule (note: not a drop-in courier upgrade for an existing copy)`
  );
}

function formatSystemRootRefusal({ version, modeFlags = [], forwardedFlags = [], rawPositional, cwd, initCwdInfo }) {
  const flagsAll = [...modeFlags, ...forwardedFlags];
  const genericWslCmd = formatShellCommand(["npx", `promptkit-os@${version}`, ...flagsAll, "<wsl-linux-project-path>"], "sh");
  const absLocalCmd = formatShellCommand(["npx", `promptkit-os@${version}`, ...flagsAll, "C:\\path\\to\\project"], "pwsh");
  const hasExplicitPositional = rawPositional != null;
  const lines = [];

  if (hasExplicitPositional) {
    lines.push(
      `refusing to resolve relative or drive-relative path '${rawPositional}' under Windows system directory (${cwd}).`
    );
    lines.push(
      "            Pass a fully qualified absolute project path (e.g. C:\\path\\to\\project or \\\\server\\share\\project), or cd into the project directory first."
    );
  } else {
    lines.push(
      `refusing unsafe implicit installation/update in Windows system directory (${cwd}) with no explicit project root.`
    );
  }

  if (initCwdInfo && initCwdInfo.kind === "unc_dir") {
    const pwshPositionalTarget = hasExplicitPositional
      ? "\\\\server\\share\\project"
      : initCwdInfo.raw;
    const pwshPositionalCmd = formatShellCommand(["npx", `promptkit-os@${version}`, ...flagsAll, pwshPositionalTarget], "pwsh");
    const rawCandidate = initCwdInfo.rawInput !== undefined ? initCwdInfo.rawInput : initCwdInfo.raw;
    const wslTarget = rawPositional == null ? parseWslUncPath(rawCandidate) : null;
    const option1 = wslTarget
      ? formatWslRecoveryLine({
          prefix: "              1) For a WSL2/Linux share",
          version,
          flagsAll,
          wslTarget,
        })
      : `              1) For a WSL2/Linux share (recommended), run via native WSL/Linux Node.js & npm: ${genericWslCmd}`;
    lines.push(
      `            INIT_CWD (${initCwdInfo.raw}) points to an existing UNC directory, which is consistent with cmd.exe's UNC working-directory fallback (cmd.exe cannot use a UNC cwd and resets child processes to ${cwd}).`
    );
    lines.push(
      "            INIT_CWD is shown for diagnostic context only and is never adopted automatically."
    );
    lines.push("            Use one of these paths instead (nothing was modified):");
    lines.push(option1);
    lines.push(
      `              2) Or pass an explicit fully qualified project root (note: PowerShell init.ps1 on UNC shares remains subject to #925 execution-policy preflight): ${pwshPositionalCmd}`
    );
    lines.push(`              3) Or target a local directory path: ${absLocalCmd}`);
    return lines.join("\n");
  }

  if (initCwdInfo && initCwdInfo.kind === "unc_non_dir") {
    lines.push(`            Diagnostic: INIT_CWD (${initCwdInfo.raw}) is a UNC path, but not a directory (diagnostic only; not adopted).`);
  } else if (initCwdInfo && initCwdInfo.kind === "missing_unc") {
    lines.push(`            Diagnostic: INIT_CWD (${initCwdInfo.raw}) points to a nonexistent UNC path (${initCwdInfo.code}; diagnostic only; not adopted).`);
  } else if (initCwdInfo && initCwdInfo.kind === "inaccessible_unc") {
    lines.push(`            Diagnostic: INIT_CWD (${initCwdInfo.raw}) is an inaccessible UNC path (${initCwdInfo.code}; diagnostic only; not adopted).`);
  } else if (initCwdInfo && initCwdInfo.kind === "malformed_unc") {
    lines.push(`            Diagnostic: INIT_CWD (${initCwdInfo.raw}) is a malformed UNC path (diagnostic only; not adopted).`);
  } else {
    lines.push(
      `            If you ran from a UNC share (e.g. \\\\wsl.localhost\\...), Windows cmd.exe/npx.cmd falls back to ${cwd} before Node/npm starts and can lose the original path.`
    );
  }

  lines.push("            Use one of these options (nothing was fetched or modified):");
  lines.push(`              1) Pass a fully qualified project root: ${absLocalCmd}`);
  lines.push(`              2) Or for a WSL2/Linux share, run via native WSL/Linux Node.js & npm: ${genericWslCmd}`);
  lines.push("              3) Or open a local project directory before running npx promptkit-os");
  return lines.join("\n");
}

function resolveProjectRoot(args, options = {}) {
  const platform = options.platform || process.platform;
  const cwd = options.cwd !== undefined ? options.cwd : process.cwd();
  const env = options.env || process.env;
  const statFn = options.statSync || fs.statSync;
  const pathImpl = options.path || (platform === "win32" ? path.win32 : path);
  const version = options.version || PKG.version;
  const modeFlags = options.modeFlags || [];
  const forwardedFlags = options.forwardedFlags || args.filter((a) => a.startsWith("-"));
  const positional = args.filter((a) => !a.startsWith("-"));
  const hasPositional = positional.length > 0;
  const rawPositional = hasPositional ? positional[0] : null;
  const rawTargetInput = hasPositional ? rawPositional : cwd;

  if (platform === "win32" && isWindowsSystemRoot(cwd, env)) {
    if (hasPositional && isFullyQualifiedWindowsPath(rawPositional)) {
      return {
        ok: true,
        root: pathImpl.resolve(cwd, rawPositional),
        rawTargetInput,
        usedPositional: true,
        fromSystemRoot: true,
        initCwdInfo: null,
      };
    }
    const initCwdInfo = classifyInitCwd(env.INIT_CWD, statFn);
    return {
      ok: false,
      reason: hasPositional ? "relative_under_system_root" : "implicit_system_root",
      initCwdInfo,
      message: formatSystemRootRefusal({
        version,
        modeFlags,
        forwardedFlags,
        rawPositional,
        cwd,
        initCwdInfo,
      }),
    };
  }

  return {
    ok: true,
    root: hasPositional ? pathImpl.resolve(cwd, rawPositional) : pathImpl.resolve(cwd),
    rawTargetInput,
    usedPositional: hasPositional,
    fromSystemRoot: false,
    initCwdInfo: null,
  };
}

function projectRootFrom(args) {
  const res = resolveProjectRoot(args);
  if (!res.ok) die(res.message);
  return res.root;
}

function normalizedDigest(digest, version) {
  if (typeof digest !== "string" || !/^[0-9a-fA-F]{64}$/.test(digest)) {
    die(`invalid SHA-256 digest for v${version} — expected exactly 64 hexadecimal characters; refusing to download, extract or execute`);
  }
  return digest.toLowerCase();
}

function expectedTarballDigest(version) {
  const override = process.env.PROMPTKIT_TARBALL_SHA256;
  const digest = override === undefined ? TARBALL_SHA256_BY_VERSION[version] : override;
  if (digest === undefined) {
    die(`no integrity pin for v${version} — refusing to download, extract or execute; supply a trusted PROMPTKIT_TARBALL_SHA256`);
  }
  return normalizedDigest(digest, version);
}

// Aborts (non-zero exit, no extract, no exec) unless `tarball` hashes to
// `expectedHex`. Comparison is constant-time. Must be called after download()
// and before extract().
function verifyTarballIntegrity(tarball, expectedHex, version) {
  const expected = Buffer.from(normalizedDigest(expectedHex, version), "hex");
  const actual = crypto.createHash("sha256").update(tarball).digest();
  if (expected.length !== actual.length || !crypto.timingSafeEqual(actual, expected)) {
    die(
      `tarball integrity mismatch for v${version} ` +
        `(expected sha256 ${expectedHex}, got ${actual.toString("hex")}): ` +
        "refusing to extract or execute — the download may have been tampered with. " +
        "If this version was just released, the pin in TARBALL_SHA256_BY_VERSION needs updating (see above)."
    );
  }
}

async function download(url) {
  process.stderr.write(`[promptkit-os] fetching ${url}\n`);
  let res;
  try {
    res = await fetch(url, { redirect: "follow", signal: AbortSignal.timeout(30_000) });
  } catch (err) {
    die(`download failed for ${url}: ${err && err.message ? err.message : String(err)}`);
  }
  if (!res.ok) die(`download failed (HTTP ${res.status}) for ${url}`);
  return Buffer.from(await res.arrayBuffer());
}

function extractToStaging(tarball, root) {
  const staging = fs.mkdtempSync(path.join(root, `${KIT_DIR}-staging-`));
  try {
    const stagedTarball = path.join(staging, ".promptkit-release.tar.gz");
    fs.writeFileSync(stagedTarball, tarball);

    const res = spawnSync("tar", ["-xzf", ".promptkit-release.tar.gz", "--strip-components=1"], { cwd: staging, stdio: "inherit" });
    if (res.error) {
      const hint = res.error.code === "ENOENT" ? "tar not found on PATH" : res.error.message;
      throw new Error(`failed to extract release tarball: ${hint} (no changes were made to ${KIT_DIR}/)`);
    }
    if (res.status !== 0) {
      throw new Error(`failed to extract release tarball (tar exit ${res.status ?? res.signal}) (no changes were made to ${KIT_DIR}/)`);
    }
    fs.rmSync(stagedTarball, { force: true });
    return staging;
  } catch (err) {
    fs.rmSync(staging, { recursive: true, force: true });
    throw err;
  }
}

function extract(tarball, root, dest, options = {}) {
  // Extract into a sibling staging directory and only publish it after tar exits 0
  // and any representative preflight check passes. A tar or preflight failure then
  // leaves no partially written .promptkit/ and no staging leftovers, so an
  // immediate retry starts clean. Staging is created inside `root` so single-directory
  // renames stay on the same filesystem.
  //
  // Every tar operand must also stay relative: GNU tar — the first `tar` on PATH inside
  // Git Bash — reads `C:\...` operands as remote host:path and dies with
  // "Cannot connect to C: resolve failed", so the older staging-temp-dir + absolute -C
  // form broke the Windows leg wherever Git Bash leads PATH. Extracting with
  // cwd=staging and a relative archive name leaves no absolute path in argv at all,
  // on GNU tar, bsdtar, and POSIX tar alike.
  const staging = extractToStaging(tarball, root);
  let backupPath = null;
  try {
    // Re-check the door here rather than before extraction: the download is
    // asynchronous and tar itself takes time, so the target could be swapped for a
    // symlink between the main() guard and the mutation below. Checking last narrows
    // that check-then-use window to the rename that follows. A refusal exits before
    // any mutation and leaves only an inert `.promptkit-staging-*` directory behind.
    kitTargetKind(dest, root);

    // Representative Windows preflight before any mutation of .promptkit/ or consumer files.
    const preflight = preflightInstaller(staging, options);
    if (!preflight.ok) {
      const err = new Error(preflight.detail);
      err.code = "PREFLIGHT_FAILED";
      err.preflight = preflight;
      throw err;
    }

    if (options.replace) {
      // --update moves the old tree aside to a sibling backup and keeps that backup
      // intact until runInstaller() confirms completion.
      const backup = path.join(root, `${KIT_DIR}-backup-${process.pid}-${Date.now()}`);
      const hadDest = fs.existsSync(dest);
      if (hadDest) backupPath = backupKitTree(dest, backup, "update");
      try {
        fs.renameSync(staging, dest);
        fs.chmodSync(dest, 0o755);
      } catch (err) {
        const restored = restoreKitTree(root, dest, backupPath, backupPath ? "update" : "fresh");
        if (!restored.ok) {
          err.message = `${err.message}; additionally failed to restore ${KIT_DIR}/ from backup ${backupPath || "(none)"}: ${restored.error}`;
        }
        throw err;
      }
      return { backupPath, mode: "update" };
    } else if (options.force && fs.existsSync(dest)) {
      // --force (Option A): create and verify a complete sibling backup of the
      // existing .promptkit/ tree before overlaying any entry from staging. Abort
      // before mutation if backup creation or validation fails.
      const backup = path.join(root, `${KIT_DIR}-backup-${process.pid}-${Date.now()}`);
      backupPath = backupKitTree(dest, backup, "force");
      try {
        for (const entry of fs.readdirSync(staging)) {
          fs.rmSync(path.join(dest, entry), { recursive: true, force: true });
          fs.renameSync(path.join(staging, entry), path.join(dest, entry));
        }
      } catch (err) {
        const restored = restoreKitTree(root, dest, backupPath, "force");
        if (!restored.ok) {
          err.message = `${err.message}; additionally failed to restore pre-overlay backup at ${backupPath}: ${restored.error}`;
        }
        throw err;
      }
      fs.rmSync(staging, { recursive: true, force: true });
      return { backupPath, mode: "force" };
    } else {
      // Fresh install (dest absent, or pre-existing empty directory permitted by
      // assertInstallTargetIsClean). Remove empty dest first if present so rename
      // publishes staging cleanly; on chmod failure clean up dest so no partial kit remains.
      if (fs.existsSync(dest)) {
        fs.rmdirSync(dest);
      }
      fs.renameSync(staging, dest);
      try {
        fs.chmodSync(dest, 0o755);
      } catch (err) {
        try { fs.rmSync(dest, { recursive: true, force: true }); } catch (_) { /* best effort */ }
        throw err;
      }
      return { backupPath: null, mode: "fresh" };
    }
  } catch (err) {
    try { fs.rmSync(staging, { recursive: true, force: true }); } catch (_) { /* best effort */ }
    throw err;
  }
}

// Issue #901: build the engine identity record for .promptkit/engine.json.
// `tarballSha256` is the verified lowercase hex digest of the downloaded release
// tarball (the pin that verifyTarballIntegrity already checked). `installedAt`
// is injectable so fixtures can pin a fixed timestamp; production uses UTC now.
function engineIdentityRecord(version, tarballSha256, installedAt) {
  return {
    version,
    channel: "courier",
    release_tag: `v${version}`,
    tarball_sha256: tarballSha256,
    installed_at: installedAt || new Date().toISOString(),
  };
}

// Atomic publish: write a temp file beside engine.json on the same filesystem
// and rename it over the destination in one step. A crash mid-write leaves the
// previous record intact instead of a torn file. The temp name carries the pid
// so two concurrent courier runs never share it.
function writeEngineIdentity(kitDir, record) {
  const dest = path.join(kitDir, "engine.json");
  const tmp = path.join(kitDir, `.engine.json.tmp-${process.pid}`);
  try {
    fs.writeFileSync(tmp, JSON.stringify(record, null, 2) + "\n", "utf8");
    fs.renameSync(tmp, dest);
  } catch (err) {
    try { fs.rmSync(tmp, { force: true }); } catch (_) { /* best effort */ }
    throw err;
  }
}

function runInstaller(kitDir, args, txStatusFile) {
  const isWindows = process.platform === "win32";
  const env = { ...process.env };
  if (txStatusFile) env.PROMPTKIT_TX_STATUS_FILE = txStatusFile;
  if (isWindows) {
    const ps = path.join(kitDir, "init.ps1");
    if (!fs.existsSync(ps)) {
      const err = new Error("init.ps1 missing from release tarball");
      err.code = "PRE_SPAWN_MISSING_INSTALLER";
      return { status: null, signal: null, preSpawnConfirmed: true, error: err };
    }
    const res = spawnSync("pwsh", ["-NoProfile", "-File", ps, ...args], { stdio: "inherit", env });
    if (res.error) {
      const hint = res.error.code === "ENOENT"
        ? "pwsh not found — PowerShell 7 is required on Windows (aka.ms/powershell); or install via native WSL/Linux Node.js (not Windows node.exe inside Git Bash/WSL)"
        : res.error.message;
      const err = new Error(`failed to launch init.ps1: ${hint}`);
      err.code = res.error.code;
      return { status: res.status ?? null, signal: res.signal ?? null, preSpawnConfirmed: false, error: err };
    }
    return { status: res.status, signal: res.signal, preSpawnConfirmed: false, error: null };
  } else {
    const sh = path.join(kitDir, "init.sh");
    if (!fs.existsSync(sh)) {
      const err = new Error("init.sh missing from release tarball");
      err.code = "PRE_SPAWN_MISSING_INSTALLER";
      return { status: null, signal: null, preSpawnConfirmed: true, error: err };
    }
    try {
      fs.chmodSync(sh, 0o755);
    } catch (err) {
      const wrapped = new Error(`failed to mark init.sh executable: ${err && err.message ? err.message : String(err)}`);
      wrapped.code = err && err.code;
      return { status: null, signal: null, preSpawnConfirmed: true, error: wrapped };
    }
    const res = spawnSync("bash", [sh, ...args], { stdio: "inherit", env });
    if (res.error) {
      const hint = res.error.code === "ENOENT"
        ? "bash not found — a POSIX shell is required to run init.sh"
        : res.error.message;
      const err = new Error(`failed to launch init.sh: ${hint}`);
      err.code = res.error.code;
      return { status: res.status ?? null, signal: res.signal ?? null, preSpawnConfirmed: false, error: err };
    }
    return { status: res.status, signal: res.signal, preSpawnConfirmed: false, error: null };
  }
}

function installerArgs(args, version) {
  return [...args, `--engine-version=v${version}`];
}

async function main() {
  const nodeMajor = parseInt(String(process.versions.node).split(".")[0], 10);
  if (nodeMajor < 18 || typeof fetch !== "function") {
    die(
      `Node 18+ is required (found ${process.versions.node}) — the courier uses global fetch.\n` +
        `            upgrade Node, or install via the canonical git submodule path:\n` +
        `            git submodule add https://github.com/${REPO}.git .promptkit && ./.promptkit/init.sh`
    );
  }
  const version = PKG.version;
  if (version === "0.0.0") {
    die(
      "this build is unreleased (version 0.0.0) — install a published version instead:\n" +
        "            npx promptkit-os@latest --balanced"
    );
  }

  const rawArgs = process.argv.slice(2);
  const args = passthroughFlags(rawArgs);
  const force = rawArgs.includes("--force");
  const update = rawArgs.includes("--update");
  if (args.includes("--help") || args.includes("-h")) {
    process.stdout.write(
`promptkit-os <version> — installs PromptKit OS into ./.promptkit and runs the canonical installer

Usage:
  npx promptkit-os@latest                 # install (interactive picker if TTY)
  npx promptkit-os@latest --balanced      # explicit profile
  npx promptkit-os@latest --lite
  npx promptkit-os@latest --turbo --experimental
  npx promptkit-os@latest /path/to/project
  npx promptkit-os@latest --update        # replace this courier install (retains backup until installer completes)

Pass-through flags: --lite --balanced --turbo --experimental --solo-fast --host= --add-host= --target= --tracking= --reconfigure
Courier flags: --force (overlay a non-empty .promptkit/ with pre-overlay backup; not recommended), --update (replace a courier install; refuses git-submodule installs)
Hosts: --host=codex targets AGENTS.md, the same file as the universal target.

Updating an existing install?
  npx promptkit-os@latest --update      # courier install (not a git submodule)
  git submodule update --remote --merge .promptkit && bash .promptkit/init.sh   # git-submodule install

The npm package is a courier, not a dependency. Removal: delete .promptkit/ (and generated
PROMPTKIT.md / docs/STATE.md if unwanted). No daemon, nothing left behind.
`
    );
    return;
  }
  if (update && force) {
    die("--update and --force are mutually exclusive — --update replaces a courier install with the release tarball; --force overlays an existing tree without removing stale files");
  }

  const forwardedFlagArgs = args.filter((a) => a.startsWith("-"));
  const modeCourierFlag = update ? ["--update"] : (force ? ["--force"] : []);
  const rootResolution = resolveProjectRoot(args, {
    version,
    modeFlags: modeCourierFlag,
    forwardedFlags: forwardedFlagArgs,
  });
  if (!rootResolution.ok) die(rootResolution.message);
  const root = rootResolution.root;
  const rawTargetInput = rootResolution.rawTargetInput;
  if (!fs.existsSync(root)) die(`project root not found: ${root}`);

  const url = `https://github.com/${REPO}/archive/refs/tags/v${version}.tar.gz`;
  const kitDir = path.join(root, KIT_DIR);
  kitTargetKind(kitDir, root);
  if (update) assertUpdatable(kitDir);
  else assertInstallTargetIsClean(kitDir, force);

  const expectedDigest = expectedTarballDigest(version);
  const tarball = await download(url);
  verifyTarballIntegrity(tarball, expectedDigest, version);
  process.stderr.write(`[promptkit-os] verified release tarball integrity (sha256) for v${version}
`);

  // Create the unique courier-owned transaction status file BEFORE mutating .promptkit/
  // so a temp-directory failure aborts cleanly without leaving a half-upgraded tree.
  let txInfo;
  try {
    txInfo = createTxStatusFile();
  } catch (err) {
    die(`failed to create transaction status file before modifying ${KIT_DIR}/: ${err && err.message ? err.message : String(err)}`);
  }

  const retryCourierArgv = ["npx", `promptkit-os@${version}`, ...modeCourierFlag, ...forwardedFlagArgs, root];
  const retryShellKind = process.platform === "win32" ? "pwsh" : "sh";
  const shDirectCmd = formatShellCommand(["bash", path.join(kitDir, "init.sh"), ...forwardedFlagArgs, root, `--engine-version=v${version}`], "sh");
  const pwshDirectCmd = formatShellCommand(["pwsh", "-NoProfile", "-File", path.join(kitDir, "init.ps1"), ...forwardedFlagArgs, root, `--engine-version=v${version}`], "pwsh");

  let extractResult;
  try {
    extractResult = extract(tarball, root, kitDir, { replace: update, force });
  } catch (err) {
    cleanupTxStatus(txInfo);
    if (err && err.code === "PREFLIGHT_FAILED") {
      die(
        formatPreflightFailure({
          version,
          modeFlags: modeCourierFlag,
          forwardedFlags: forwardedFlagArgs,
          root,
          rawTargetInput,
          detail: err.message,
          policyRejected: Boolean(err.preflight && err.preflight.policyRejected),
        })
      );
    }
    throw err;
  }
  const { backupPath, mode } = extractResult;
  // Issue #901: record archive provenance (.promptkit/engine.json) BEFORE the
  // canonical installer runs, using the digest the pin check already verified.
  // On --update the whole tree was just replaced, so no stale record survives;
  // on a fresh install the tree did not exist. writeEngineIdentity() writes only
  // .promptkit/engine.json — it does not touch PROMPTKIT.md or docs/STATE.md (the
  // downstream init.sh/init.ps1 installer owns PROMPTKIT.md and stamping
  // docs/STATE.md's Engine Version row when changed). A write failure aborts loudly
  // instead of shipping a kit doctor cannot identify, and restores the previous kit
  // backup (or removes the fresh kit) since the installer has not started yet.
  try {
    writeEngineIdentity(kitDir, engineIdentityRecord(version, expectedDigest));
  } catch (err) {
    const restored = restoreKitTree(root, kitDir, backupPath, mode);
    if (restored.ok) {
      cleanupTxStatus(txInfo);
      if (restored.cleanupWarning) {
        process.stderr.write(`[promptkit-os] warning: ${restored.cleanupWarning}\n`);
      }
    }
    const restoreNote = restored.ok
      ? (mode === "fresh" ? `removed newly created ${KIT_DIR}/.` : `restored previous ${KIT_DIR}/ from backup.`)
      : `also failed to restore ${KIT_DIR}/ (${restored.error}); backup preserved at ${backupPath || "(none)"} (tx status: ${txInfo.file}).`;
    die(
      `failed to write ${KIT_DIR}/engine.json: ${err && err.message ? err.message : String(err)} — ` +
        `refusing to hide the failure; ${restoreNote}`
    );
  }
  process.stderr.write(`[promptkit-os] wrote ${KIT_DIR}/engine.json (archive provenance for v${version})\n`);
  process.stderr.write(`[promptkit-os] extracted release v${version} into ${KIT_DIR}/\n`);

  const forwardedArgs = installerArgs(args, version);
  const runRes = runInstaller(kitDir, forwardedArgs, txInfo.file);
  const installerName = process.platform === "win32" ? "init.ps1" : "init.sh";
  const tx = readTxStatus(txInfo.file);
  const decision = decideRecoveryAction({
    exitCode: runRes.status,
    signal: runRes.signal,
    spawnError: runRes.error,
    preSpawnConfirmed: Boolean(runRes.preSpawnConfirmed),
    txKind: tx.kind,
  });

  if (decision.action === "SUCCESS" || decision.action === "SUCCESS_LEGACY") {
    const txClean = cleanupTxStatus(txInfo);
    if (!txClean.ok) {
      process.stderr.write(`[promptkit-os] warning: failed to remove transaction status dir ${txInfo.dir}: ${txClean.error}\n`);
    }
    const bkpClean = cleanupBackupDirectory(backupPath, version);
    if (!bkpClean.ok) {
      die(bkpClean.error);
    }
    process.stderr.write(
      `[promptkit-os] ${KIT_DIR}/ is a courier copy with no upstream — commit it for a reproducible install, ` +
        `or add ${KIT_DIR}/ to .gitignore and reinstall with npx promptkit-os@latest; git submodule update does not apply.\n`
    );
    return;
  }

  if (decision.action === "RESTORE_AND_CANCEL" || decision.action === "RESTORE_AND_FAIL") {
    const restored = restoreKitTree(root, kitDir, backupPath, mode);
    if (!restored.ok) {
      const cause = runRes.error ? runRes.error.message : `${installerName} exited ${runRes.status ?? runRes.signal}`;
      die(
        `${cause} (${decision.reason}), AND failed to restore ${KIT_DIR}/: ${restored.error}\n` +
          `            Preserved backup: ${backupPath || "(none)"}\n` +
          `            Preserved transaction status: ${txInfo.file}\n` +
          `            Manual recovery: replace ${KIT_DIR}/ with ${backupPath || "your previous kit"}, or complete configuration of v${version} with:\n` +
          `              ${shDirectCmd}   (POSIX / Git Bash)\n` +
          `              ${pwshDirectCmd}   (Windows)`
      );
    }
    if (restored.cleanupWarning) {
      process.stderr.write(`[promptkit-os] warning: ${restored.cleanupWarning}\n`);
    }
    const txClean = cleanupTxStatus(txInfo);
    if (!txClean.ok) {
      process.stderr.write(`[promptkit-os] warning: failed to remove transaction status dir ${txInfo.dir}: ${txClean.error}\n`);
    }
    if (decision.action === "RESTORE_AND_CANCEL") {
      if (mode === "fresh") {
        process.stderr.write(`[promptkit-os] setup cancelled (${tx.kind}) — removed the newly created ${KIT_DIR}/\n`);
      } else {
        process.stderr.write(`[promptkit-os] setup cancelled (${tx.kind}) — restored previous ${KIT_DIR}/ from backup; no upgrade to v${version} was applied\n`);
      }
      process.exit(130);
    }
    const cause = runRes.error ? runRes.error.message : `${installerName} failed (exit ${runRes.status ?? runRes.signal})`;
    const stateDesc = mode === "fresh"
      ? `removed the newly created ${KIT_DIR}/ (any newly created empty project directories were left in place).`
      : `restored previous ${KIT_DIR}/ and its engine.json from backup (v${version} was not applied; any newly created empty project directories were left in place).`;
    const retryCmd = formatShellCommand(retryCourierArgv, retryShellKind);
    die(
      `${cause} (${decision.reason}) — ${stateDesc}\n` +
        `            After fixing the underlying cause, retry: ${retryCmd}`
    );
  }

  // PRESERVE_UNCERTAIN: contradictory success, missing/unknown handshake on failure
  // or cancel, unclassified/contradictory spawn errors, ROLLBACK_FAILED, or post-commit failure.
  const exitLabel = (runRes.status !== null && runRes.status !== undefined)
    ? runRes.status
    : (runRes.signal || (runRes.error ? `error (${runRes.error.message})` : "unknown"));
  const repairGuidance = tx.kind === "COMMITTED" && runRes.status !== 0
    ? `            Consumer files were already updated by ${installerName} (${exitLabel}); do not blindly revert ${KIT_DIR}/.\n` +
      `            Inspect the output above and run pk:doctor to verify installation consistency.`
    : `            ${KIT_DIR}/ currently holds v${version}, while host directives or consumer files may still reflect the previous state.\n` +
      `            To finish configuring the installed v${version} kit:\n` +
      `              ${shDirectCmd}   (POSIX / Git Bash)\n` +
      `              ${pwshDirectCmd}   (Windows)\n` +
      (backupPath
        ? `            Or to manually revert ${KIT_DIR}/, inspect and restore the preserved backup: ${backupPath}`
        : `            Or inspect and remove ${KIT_DIR}/ manually if you want to retry a fresh install.`);
  process.stderr.write(
    `[promptkit-os] ${installerName} terminated (${exitLabel}) with unverified recovery state (${decision.reason}).\n` +
      (tx.reason ? `[promptkit-os] Handshake detail: ${tx.reason}\n` : "") +
      (backupPath ? `[promptkit-os] Preserved backup: ${backupPath}\n` : "") +
      `[promptkit-os] Preserved transaction status: ${txInfo.file}\n` +
      `${repairGuidance}\n`
  );
  process.exit(runRes.status === 130 ? 130 : 1);
}

if (require.main === module) {
  main().catch((err) => die(err && err.message ? err.message : String(err)));
} else {
  module.exports = {
    verifyTarballIntegrity,
    expectedTarballDigest,
    TARBALL_SHA256_BY_VERSION,
    installerArgs,
    engineIdentityRecord,
    writeEngineIdentity,
    parseTxStatus,
    readTxStatus,
    decideRecoveryAction,
    preflightInstaller,
    backupKitTree,
    verifyBackupStructure,
    restoreKitTree,
    cleanupBackupDirectory,
    formatShellCommand,
    quoteShArg,
    quotePwshArg,
    isWindowsSystemRoot,
    isFullyQualifiedWindowsPath,
    parseWslUncPath,
    classifyInitCwd,
    formatSystemRootRefusal,
    formatPreflightFailure,
    resolveProjectRoot,
  };
}

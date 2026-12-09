/**
 * Version logic for wtrgt. See AGENTS.md "Versioning (hard rule)".
 *
 * MAJOR.MINOR and the baseline commit live in Config/Version.xcconfig.
 * PATCH and the Apple build number are computed from git at build time:
 *   PATCH(c) = starting PATCH + count(c) - count(B)
 * where count() is `git rev-list --first-parent --count` and B is the
 * baseline commit. A side branch (or PR merge ref) gets the version it
 * will have on landing: merge-base count + 1.
 *
 * Usage (Bun, never Node):
 *   bun scripts/version.ts --print               compute MARKETING_VERSION
 *   bun scripts/version.ts --print-build-number  compute CURRENT_PROJECT_VERSION
 *   bun scripts/version.ts --emit-xcconfig       write Config/Version.generated.xcconfig
 *   bun scripts/version.ts --check [--check-built Wtrgt.app]
 *                                                validate + PR-bump gate (CI step)
 *   bun scripts/version.ts --help                show this help
 */

import { existsSync, readdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { execFileSync, execSync } from "node:child_process";
import { join } from "node:path";

export interface VersionBaselineInfo {
  /** MAJOR.MINOR line, e.g. "1.0" (from Config/Version.xcconfig). */
  majorMinor: string;
  /** Fallback full version in the xcconfig, e.g. "1.0.11". */
  fallbackVersion: string;
  /** Baseline commit SHA where the MAJOR.MINOR line started. */
  baselineCommit: string;
  /** PATCH value of the baseline commit. */
  startingPatch: number;
}

export interface ResolveOptions {
  commit?: string;
  mainRef?: string;
  cwd?: string;
}

const VERSION_RE = /^\d+\.\d+\.\d+$/;
const MAJOR_MINOR_RE = /^\d+\.\d+$/;
const COMMIT_RE = /^[0-9a-f]{40}$/;

export function isValidVersion(version: string): boolean {
  return VERSION_RE.test(version);
}

export function parseMajorMinor(version: string): string {
  if (!isValidVersion(version)) {
    throw new Error(`Invalid version "${version}": expected MAJOR.MINOR.PATCH`);
  }
  const parts = version.split(".");
  return `${parts[0]}.${parts[1]}`;
}

export function computePatch(startingPatch: number, countC: number, countB: number): number {
  return startingPatch + countC - countB;
}

export function computeVersion(majorMinor: string, startingPatch: number, countC: number, countB: number): string {
  const patch = computePatch(startingPatch, countC, countB);
  return `${majorMinor}.${patch}`;
}

/** PATCH the side branch will have when it lands: merge-base count + 1. */
export function computeLandingPatch(startingPatch: number, countMergeBase: number, countB: number): number {
  return computePatch(startingPatch, countMergeBase + 1, countB);
}

function git(args: string, cwd?: string): string {
  return execSync(`git ${args}`, { encoding: "utf8", cwd, stdio: ["ignore", "pipe", "pipe"] }).trim();
}

export function firstParentCount(commit: string, cwd?: string): number {
  const out = git(`rev-list --first-parent --count ${commit}`, cwd);
  const n = Number(out);
  if (!Number.isInteger(n) || n < 0) {
    throw new Error(`Unexpected first-parent count for ${commit}: "${out}"`);
  }
  return n;
}

export function mergeBase(a: string, b: string, cwd?: string): string {
  return git(`merge-base ${a} ${b}`, cwd);
}

/** Prefer origin/main, fall back to local main. */
export function resolveMainRef(cwd?: string): string {
  for (const ref of ["origin/main", "main"]) {
    try {
      git(`rev-parse --verify ${ref}`, cwd);
      return ref;
    } catch {
      continue;
    }
  }
  return "main";
}

/**
 * True when the commit sits on the first-parent chain of the default
 * branch (`git rev-list --first-parent <mainRef>`), regardless of the
 * checked-out branch name. GitHub Actions `actions/checkout` always
 * leaves HEAD detached, so the branch name cannot decide this.
 */
export function isCommitOnMainChain(opts: ResolveOptions = {}): boolean {
  const commit = opts.commit ?? "HEAD";
  const mainRef = opts.mainRef ?? resolveMainRef(opts.cwd);
  let commitSha: string;
  try {
    commitSha = git(`rev-parse ${commit}`, opts.cwd);
  } catch {
    return false;
  }
  let chain: string;
  try {
    chain = git(`rev-list --first-parent ${mainRef}`, opts.cwd);
  } catch {
    return false;
  }
  return chain.split("\n").some((line) => line.trim() === commitSha);
}

function parseXcconfig(text: string): Map<string, string> {
  const settings = new Map<string, string>();
  for (const rawLine of text.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (line === "" || line.startsWith("//") || line.startsWith("#")) continue;
    const eq = line.indexOf("=");
    if (eq === -1) continue;
    settings.set(line.slice(0, eq).trim(), line.slice(eq + 1).trim());
  }
  return settings;
}

export function parseBaselineXcconfig(text: string): VersionBaselineInfo {
  const settings = parseXcconfig(text);
  const majorMinor = settings.get("WTRGT_VERSION_MAJOR_MINOR");
  const baselineCommit = settings.get("WTRGT_VERSION_BASELINE_COMMIT");
  const startingPatchRaw = settings.get("WTRGT_VERSION_STARTING_PATCH");
  const fallbackVersion = settings.get("WTRGT_MARKETING_VERSION");
  if (majorMinor === undefined || !MAJOR_MINOR_RE.test(majorMinor)) {
    throw new Error(`WTRGT_VERSION_MAJOR_MINOR must be MAJOR.MINOR, got "${String(majorMinor)}"`);
  }
  if (baselineCommit === undefined || !COMMIT_RE.test(baselineCommit)) {
    throw new Error(`WTRGT_VERSION_BASELINE_COMMIT must be a 40-char commit SHA, got "${String(baselineCommit)}"`);
  }
  const startingPatch = Number(startingPatchRaw);
  if (startingPatchRaw === undefined || !Number.isInteger(startingPatch) || startingPatch < 0) {
    throw new Error(`WTRGT_VERSION_STARTING_PATCH must be a non-negative integer, got "${String(startingPatchRaw)}"`);
  }
  if (fallbackVersion === undefined || !isValidVersion(fallbackVersion)) {
    throw new Error(`WTRGT_MARKETING_VERSION fallback must be MAJOR.MINOR.PATCH, got "${String(fallbackVersion)}"`);
  }
  return { majorMinor, fallbackVersion, baselineCommit, startingPatch: startingPatch as number };
}

export function readBaseline(cwd?: string): VersionBaselineInfo {
  const root = cwd ?? process.cwd();
  const path = join(root, "Config", "Version.xcconfig");
  let text: string;
  try {
    text = readFileSync(path, "utf8");
  } catch {
    throw new Error(`Missing checked-in version file ${path} (expected Config/Version.xcconfig)`);
  }
  return parseBaselineXcconfig(text);
}

/** Version of the given commit itself (correct when on main). */
export function resolveHeadVersion(opts: ResolveOptions = {}): string {
  const info = readBaseline(opts.cwd);
  const countB = firstParentCount(info.baselineCommit, opts.cwd);
  const countC = firstParentCount(opts.commit ?? "HEAD", opts.cwd);
  return computeVersion(info.majorMinor, info.startingPatch, countC, countB);
}

/** Version the current HEAD will have once merged onto main. */
export function resolveLandingVersion(opts: ResolveOptions = {}): string {
  const info = readBaseline(opts.cwd);
  const countB = firstParentCount(info.baselineCommit, opts.cwd);
  const mainRef = opts.mainRef ?? resolveMainRef(opts.cwd);
  const base = mergeBase(opts.commit ?? "HEAD", mainRef, opts.cwd);
  const countBase = firstParentCount(base, opts.cwd);
  const patch = computeLandingPatch(info.startingPatch, countBase, countB);
  return `${info.majorMinor}.${patch}`;
}

/** Apple build number: first-parent commit count of the commit being built. */
export function resolveBuildNumber(opts: ResolveOptions = {}): number {
  return firstParentCount(opts.commit ?? "HEAD", opts.cwd);
}

/**
 * App version for the current checkout: HEAD's version when HEAD is on
 * the default branch's first-parent chain, otherwise the landing
 * version (merge-base + 1) for a side branch (see rule point 2).
 * Branch names are not used: checkout is detached in CI.
 */
export function resolveVersion(opts: ResolveOptions = {}): string {
  const mainRef = opts.mainRef ?? resolveMainRef(opts.cwd);
  const commit = opts.commit ?? "HEAD";
  if (commit !== "HEAD") {
    return resolveHeadVersion({ ...opts, mainRef, commit });
  }
  if (isCommitOnMainChain({ commit, mainRef, cwd: opts.cwd })) {
    return resolveHeadVersion({ ...opts, mainRef, commit });
  }
  return resolveLandingVersion({ ...opts, mainRef, commit });
}

/** Xcode entry point: stamp MARKETING_VERSION + CURRENT_PROJECT_VERSION from git. */
export function emitXcconfigContent(version: string, buildNumber: number): string {
  return [
    "// Generated by scripts/version.ts - do not edit.",
    "// Regenerate with: bun scripts/version.ts --emit-xcconfig",
    `WTRGT_MARKETING_VERSION = ${version}`,
    `WTRGT_BUILD_NUMBER = ${buildNumber}`,
    "",
  ].join("\n");
}

export function emitXcconfig(opts: ResolveOptions = {}): { version: string; buildNumber: number; path: string } {
  const root = opts.cwd ?? process.cwd();
  const version = resolveVersion(opts);
  const buildNumber = resolveBuildNumber(opts);
  const path = join(root, "Config", "Version.generated.xcconfig");
  writeFileSync(path, emitXcconfigContent(version, buildNumber));
  return { version, buildNumber, path };
}

const SWIFT_SOURCE_DIRS = ["Wtrgt", "WtrgtKit", "WtrgtWidgets", "WtrgtUITests", "WtrgtCore/Sources"];

export function findHardcodedVersionStrings(cwd?: string): string[] {
  const root = cwd ?? process.cwd();
  const hits: string[] = [];
  const pattern = /\bv\d+\.\d+(?:\.\d+)?\b/;
  for (const dirName of SWIFT_SOURCE_DIRS) {
    const dir = join(root, dirName);
    if (!existsSync(dir)) continue;
    const stack: string[] = [dir];
    while (stack.length > 0) {
      const current = stack.pop() as string;
      for (const entry of readdirSync(current)) {
        const full = join(current, entry);
        const st = statSync(full);
        if (st.isDirectory()) {
          stack.push(full);
        } else if (full.endsWith(".swift")) {
          if (pattern.test(readFileSync(full, "utf8"))) hits.push(full);
        }
      }
    }
  }
  return hits;
}

function readPlistString(plistText: string, key: string): string | null {
  const pattern = new RegExp(`<key>${key}</key>\\s*<string>([^<]*)</string>`);
  const match = plistText.match(pattern);
  return match ? match[1] : null;
}

/** Built Info.plists are binary; convert to XML so values can be read. */
function readPlistXml(plistPath: string): string {
  try {
    return execFileSync("plutil", ["-convert", "xml1", "-o", "-", plistPath], {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    });
  } catch {
    return readFileSync(plistPath, "utf8");
  }
}

/** Compare a built .app (or its Info.plist) against the computed version. */
export function checkBuiltApp(appPath: string, cwd?: string): { marketingVersion: string; buildNumber: string } {
  const plistPath = appPath.endsWith("Info.plist") ? appPath : join(appPath, "Info.plist");
  if (!existsSync(plistPath)) {
    throw new Error(`No Info.plist found at ${plistPath} for --check-built`);
  }
  const text = readPlistXml(plistPath);
  const marketing = readPlistString(text, "CFBundleShortVersionString");
  const build = readPlistString(text, "CFBundleVersion");
  if (marketing === null) {
    throw new Error(`CFBundleShortVersionString missing from ${plistPath}`);
  }
  if (build === null) {
    throw new Error(`CFBundleVersion missing from ${plistPath}`);
  }
  const expectedVersion = resolveVersion({ cwd });
  const expectedBuild = String(resolveBuildNumber({ cwd }));
  if (marketing !== expectedVersion) {
    throw new Error(`Built CFBundleShortVersionString "${marketing}" does not match computed version "${expectedVersion}"`);
  }
  if (build !== expectedBuild) {
    throw new Error(`Built CFBundleVersion "${build}" does not match computed build number "${expectedBuild}"`);
  }
  return { marketingVersion: marketing, buildNumber: build };
}

function readBaselineFromGit(ref: string, cwd?: string): VersionBaselineInfo | null {
  try {
    const text = execSync(`git show ${ref}:Config/Version.xcconfig`, {
      encoding: "utf8",
      cwd,
      stdio: ["ignore", "pipe", "pipe"],
    });
    return parseBaselineXcconfig(text);
  } catch {
    return null;
  }
}

export function checkIntentionalBump(input: {
  baseRef: string;
  labels: string[];
  body: string;
  cwd?: string;
}): { changed: boolean; declared: boolean } {
  const cwd = input.cwd;
  const base = readBaselineFromGit(input.baseRef, cwd);
  if (base === null) {
    // Establishing the first baseline (base has no version file) is setup, not a bump.
    return { changed: false, declared: true };
  }
  const head = readBaseline(cwd);
  const changed =
    base.majorMinor !== head.majorMinor ||
    base.baselineCommit !== head.baselineCommit ||
    base.startingPatch !== head.startingPatch;
  if (!changed) return { changed: false, declared: true };
  const hasLabel = input.labels.some((label) => label.toLowerCase() === "version-bump");
  const bodyDeclares = /version-bump/i.test(input.body);
  return { changed: true, declared: hasLabel || bodyDeclares };
}

function printUsage(): void {
  console.log([
    "Version logic for wtrgt (Bun, never Node). See AGENTS.md \"Versioning (hard rule)\".",
    "",
    "  --print                 print MARKETING_VERSION for the current checkout",
    "  --print-build-number    print CURRENT_PROJECT_VERSION (first-parent count of HEAD)",
    "  --emit-xcconfig         write Config/Version.generated.xcconfig from git",
    "  --check [--check-built Wtrgt.app]",
    "                          validate version + PR-bump gate (the CI step)",
    "  --base-ref=REF          base ref for the PR-bump gate (default: $BASE_REF or origin/main)",
    "  --help                  show this help",
    "",
    "Tests: bun test scripts/version.test.ts",
  ].join("\n"));
}

function main(): void {
  const args = process.argv.slice(2);
  const hasCheck = args.includes("--check");
  const builtFlag = args.find((a) => a.startsWith("--check-built="));
  const builtIndex = args.indexOf("--check-built");
  const builtValue = builtFlag
    ? builtFlag.slice("--check-built=".length)
    : builtIndex >= 0
      ? args[builtIndex + 1]
      : undefined;
  const baseRefFlag = args.find((a) => a.startsWith("--base-ref="));

  if (args.includes("--help")) {
    printUsage();
    return;
  }
  if (!hasCheck && args.includes("--emit-xcconfig")) {
    const { version, buildNumber, path } = emitXcconfig();
    console.log(`Wrote ${path}: ${version} (build ${buildNumber})`);
    return;
  }
  if (!hasCheck && args.includes("--print-build-number")) {
    console.log(resolveBuildNumber());
    return;
  }
  if (!hasCheck && args.includes("--print")) {
    console.log(resolveVersion());
    return;
  }
  if (hasCheck) {
    const version = resolveVersion();
    if (!isValidVersion(version)) {
      console.error(`Computed version "${version}" is not MAJOR.MINOR.PATCH`);
      process.exit(1);
    }
    const info = readBaseline();
    if (!version.startsWith(`${info.majorMinor}.`)) {
      console.error(`Computed version "${version}" does not start with MAJOR.MINOR "${info.majorMinor}" from Config/Version.xcconfig`);
      process.exit(1);
    }
    if (!isValidVersion(info.fallbackVersion)) {
      console.error(`Checked-in fallback version "${info.fallbackVersion}" is not MAJOR.MINOR.PATCH`);
      process.exit(1);
    }
    const hardcoded = findHardcodedVersionStrings();
    if (hardcoded.length > 0) {
      console.error(`Hardcoded version strings found (use the computed version): ${hardcoded.join(", ")}`);
      process.exit(1);
    }
    if (builtValue !== undefined) {
      try {
        const built = checkBuiltApp(builtValue);
        console.log(`Built product: CFBundleShortVersionString=${built.marketingVersion} CFBundleVersion=${built.buildNumber}`);
      } catch (err) {
        console.error(err instanceof Error ? err.message : String(err));
        process.exit(1);
      }
    }
    const eventName = process.env["GITHUB_EVENT_NAME"] ?? "";
    const baseRef = baseRefFlag ? baseRefFlag.slice("--base-ref=".length) : (process.env["BASE_REF"] ?? "origin/main");
    const isPR = eventName === "pull_request" || baseRefFlag !== undefined;
    if (isPR) {
      let labels: string[] = [];
      try {
        const parsed: unknown = JSON.parse(process.env["PR_LABELS"] ?? "[]");
        labels = Array.isArray(parsed) ? (parsed as string[]) : [];
      } catch {
        labels = [];
      }
      const body = process.env["PR_BODY"] ?? "";
      const result = checkIntentionalBump({ baseRef, labels, body });
      if (result.changed && !result.declared) {
        console.error(
          `MAJOR.MINOR or baseline changed vs ${baseRef} without a deliberate bump (add the "version-bump" label or mention version-bump in the PR body)`,
        );
        process.exit(1);
      }
    }
    console.log(version);
    return;
  }
  // Default: print the app version.
  console.log(resolveVersion());
}

const invokedAsScript = process.argv[1] !== undefined && process.argv[1].endsWith("version.ts");
if (invokedAsScript) {
  main();
}


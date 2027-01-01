import { existsSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";

import differences from "./differences.json" with { type: "json" };

const here = import.meta.dir;
const root = join(here, "../..");
const core = dirname(Bun.resolveSync("@tanstack/query-core/package.json", root));
const { version } = JSON.parse(readFileSync(join(core, "package.json"), "utf8")) as { version: string };
const upstream = join(here, ".query", version);
const folder = mkdtempSync(join(tmpdir(), "tanstack-query-qml-"));

async function run(command: string[]) {
  const child = Bun.spawn(command, { stdout: "ignore", stderr: "pipe" });

  const errors = await new Response(child.stderr).text();

  if ((await child.exited) !== 0) throw new Error(`This command failed: ${command.join(" ")}\n${errors}`);
}

/** Get TanStack's own tests for the version of query-core in package.json. */
async function download() {
  if (existsSync(join(upstream, "packages/query-core"))) return;

  const tag = `@tanstack/query-core@${version}`;

  rmSync(upstream, { recursive: true, force: true });
  await run([
    ...["git", "-c", "advice.detachedHead=false", "clone", "--quiet", "--depth", "1", "--filter=blob:none", "--sparse"],
    ...["--branch", tag, "https://github.com/TanStack/query.git", upstream],
  ]);
  await run(["git", "-C", upstream, "sparse-checkout", "set", "--cone", "packages/query-core", "packages/query-test-utils"]);
}

await download();

const testFolder = join(upstream, "packages/query-core/src/__tests__");

const only = process.env.ONLY ?? "";

const files = readdirSync(testFolder).filter((name) => /\.test\.tsx?$/.test(name) && name.includes(only));

const template = readFileSync(join(here, "Suite.qml.txt"), "utf8");

const readSuiteName = (file: string) => file.split(".")[0] as string;

/** How many tests each file has, from its text. So a test that does not run, and does not report that, is a problem too. */
const counts = files.map((file) => ({
  file,
  suite: readSuiteName(file),
  count: [...readFileSync(join(testFolder, file), "utf8").matchAll(/^\s*(it|test)\(/gm)].length,
}));

const waiting = [...files];

/** Each test file gets its own copy of TanStack Query, as in Vitest. */
async function buildNext() {
  for (let file = waiting.pop(); file !== undefined; file = waiting.pop()) {
    const name = readSuiteName(file);

    await run(["bun", join(here, "build.ts"), core, join(testFolder, file), join(folder, `${name}.mjs`)]);
    writeFileSync(join(folder, `tst_${name}.qml`), template.replaceAll("SUITE", name));
  }
}

await Promise.all(Array.from({ length: 4 }, buildNext));

const { QT5_PYTHON, QT5_BIN = "/usr/lib/qt5/bin", QT6_PYTHON } = process.env;

const runs = [
  { name: "Qt 5.15", command: QT5_PYTHON ? [QT5_PYTHON, join(root, "tools/qmltestrunner.py")] : [join(QT5_BIN, "qmltestrunner")] },
  ...(QT6_PYTHON ? [{ name: "Qt 6", command: [QT6_PYTHON, join(root, "tools/qmltestrunner6.py")] }] : []),
];

// With `files` from a folder, a file that is not there would be no problem. This number belongs to the version in package.json.
const TOTAL = 507;

const known = new Map(Object.entries(differences as Record<string, { suite: string; reason: string; failure: string }>));

async function check({ name, command }: (typeof runs)[number]) {
  const child = Bun.spawn([...command, "-input", folder], {
    env: { ...process.env, QT_QPA_PLATFORM: "offscreen", QT_QUICK_BACKEND: "software", QT_FORCE_STDERR_LOGGING: "1" },
    stdout: "pipe",
    stderr: "pipe",
  });
  const output = (await Promise.all([new Response(child.stdout).text(), new Response(child.stderr).text()])).join("\n");
  const code = await child.exited;

  const results = [...output.matchAll(/RESULT (\{.*\})/g)].map(
    ([, text]) => JSON.parse(text as string) as { suite: string; name: string; failure: string | null },
  );

  // A known test that fails for another reason, or that did not run, is a problem too.
  const wrong = results.filter(({ name, failure }) => failure !== (known.get(name)?.failure ?? null));
  const missing = [...known]
    .filter(([name, { suite }]) => (only === "" || counts.some((file) => file.suite === suite)) && !results.some((result) => result.name === name))
    .map(([name]) => name);
  const lost = counts
    .map(({ file, suite, count }) => ({ file, count, seen: results.filter((result) => result.suite === suite).length }))
    .filter(({ count, seen }) => count !== seen);
  const isShort = only === "" && results.length !== TOTAL;
  const passed = results.filter(({ failure }) => failure === null).length;

  console.log(`${name}: ${passed} of ${results.length} tests of TanStack Query ${version} pass`);
  for (const result of wrong) console.log(`- ${result.name}\n    ${result.failure ?? "passes now, so remove it from differences.json"}`);
  for (const test of missing) console.log(`- ${test}\n    did not run`);
  if (isShort) console.log(`- ${TOTAL - results.length} of the ${TOTAL} tests did not run`);
  for (const { file, count, seen } of lost) console.log(`- ${file}\n    ${seen} of its ${count} tests ran`);
  if (code !== 0) console.log(output.replace(/^.*RESULT .*$\n/gm, "").slice(-6000));

  return code === 0 && results.length > 0 && wrong.length === 0 && missing.length === 0 && lost.length === 0 && !isShort;
}

const isGood = (await Promise.all(runs.map(check))).every(Boolean);

if (process.env.KEEP) console.log(folder);
else rmSync(folder, { recursive: true, force: true });
process.exit(isGood ? 0 : 1);

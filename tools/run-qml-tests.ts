import { cpSync, readdirSync } from "node:fs";
import { join } from "node:path";

const root = join(import.meta.dir, "..");

// QT5_PYTHON is a Python with the PyQt5 wheel, and QT6_PYTHON is one with PySide6. QT5_BIN is the folder of the Qt 5.15 tools.
const { QT5_PYTHON, QT5_BIN = "/usr/lib/qt5/bin", QT6_PYTHON } = process.env;

const qt5 = QT5_PYTHON
  ? [QT5_PYTHON, join(root, "tools/qmltestrunner.py")]
  : [join(QT5_BIN, "qmltestrunner")];

const runs: { name: string; command: string[]; env?: Record<string, string> }[] = [
  { name: "Qt 5.15", command: qt5 },
  // With this variable, Qt 5.15 collects garbage at each step. So a fault of its memory shows in each run.
  { name: "Qt 5.15 with constant garbage collection", command: qt5, env: { QV4_MM_AGGRESSIVE_GC: "1" } },
];

if (QT6_PYTHON) {
  runs.push({ name: "Qt 6", command: [QT6_PYTHON, join(root, "tools/qmltestrunner6.py")] });
}

const server = Bun.serve({
  hostname: "127.0.0.1",
  port: 0,
  fetch: async ({ url }) => {
    const { pathname } = new URL(url);

    if (pathname === "/books.json") return Response.json([{ title: "Emma" }, { title: "Persuasion" }]);

    if (pathname.startsWith("/title/")) return Response.json([{ title: pathname.slice(7) }]);

    const file = Bun.file(join(root, pathname));
    const isPublic = /^\/(tests\/remote|tanstack-query)\/[\w.-]+$/.test(pathname);

    return isPublic && (await file.exists()) ? new Response(file) : new Response(null, { status: 404 });
  },
});

await Bun.write(join(root, "tests/server.js"), `.pragma library\nvar address = "${server.url.origin}";\n`);

// The example is an app, so it has its own copy of the folder.
cpSync(join(root, "tanstack-query"), join(root, "example/tanstack-query"), { recursive: true });

const files = readdirSync(join(root, "tests")).filter((name) => /^tst_.*\.qml$/.test(name));

// Qt Test takes a function such as `test_saved_data` for the data of `test_saved`, and never runs it.
for (const file of files) {
  const names = new Set([...(await Bun.file(join(root, "tests", file)).text()).matchAll(/function\s+(test_\w+)/g)].map(([, name = ""]) => name));
  const skipped = [...names].filter((name) => name.endsWith("_data") && !names.has(name.slice(0, -5)));

  if (skipped.length > 0) throw new Error(`Qt never runs ${skipped.join(", ")} in ${file}. Give it a name that does not end with _data.`);
}

const results = await Promise.all(
  runs.flatMap(({ name, command, env }) =>
    files.map(async (file) => {
      const child = Bun.spawn([...command, "-input", join(root, "tests", file)], {
        env: {
          ...process.env,
          QT_QPA_PLATFORM: "offscreen",
          QT_QUICK_BACKEND: "software",
          QT_FORCE_STDERR_LOGGING: "1",
          ...env,
        },
        stdout: "pipe",
        stderr: "pipe",
      });
      const output = (await Promise.all([new Response(child.stdout).text(), new Response(child.stderr).text()])).join("");
      const code = await child.exited;
      // Qt only gives a warning for a binding that reads a missing value, and for a function of a removed component.
      const warnings = output.split("\n").filter((line) => /tanstack-query\/.*(Error|Warning)|TypeError|QQmlVMEMetaObject/.test(line));
      const isGood = code === 0 && warnings.length === 0;

      console.log(`${isGood ? "PASS" : "FAIL"} ${name}, ${file}: ${/Totals:.*/.exec(output)?.[0] ?? `exit ${code}`}`);
      if (!isGood) console.log(output);

      return isGood;
    }),
  ),
);

await server.stop(true);
process.exit(results.every(Boolean) ? 0 : 1);

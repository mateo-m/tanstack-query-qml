import { readFileSync } from "node:fs";
import { basename, dirname, join } from "node:path";

import type { Plugin } from "esbuild";
import { transform } from "esbuild";
import { buildForQml } from "qml-modern-js";

const here = import.meta.dir;

/** Usage: bun build.ts <folder of query-core> <test file of TanStack> <bundle to write> */
const [core, testFile, outfile] = process.argv.slice(2) as [string, string, string];

// In QML these are not globals. So a test, and the TanStack Query that it tests, read them from the page of `browser.ts`.
const define = Object.fromEntries([
  ["globalThis", "testWindow"],
  ["Date.now", "testWindow.now"],
  ["process", "testWindow.nodeProcess"],
  ["process.env.NODE_ENV", "testWindow.nodeEnv"],
  ...["window", "document", "navigator", "console", "AggregateError", "Event", "setTimeout", "clearTimeout", "setInterval", "clearInterval", "queueMicrotask"].map(
    (name) => [name, `testWindow.${name}`],
  ),
]) as Record<string, string>;

const plugin: Plugin = {
  name: "upstream",
  setup: ({ onLoad, onResolve }) => {
    onResolve({ filter: /^upstream-test$/ }, () => ({ path: testFile }));
    onResolve({ filter: /^vitest$/ }, () => ({ path: join(here, "vitest.ts") }));
    onResolve({ filter: /^@tanstack\/query-test-utils$/ }, () => ({
      path: join(testFile, "../../../../query-test-utils/src/index.ts"),
    }));
    // The tests run on the files of the npm package, which are also the files in `query-core.mjs`.
    onResolve({ filter: /^\.\.(\/\w+)?$/ }, ({ path, importer }) =>
      dirname(importer) === dirname(testFile)
        ? { path: join(core, "build/modern", `${path === ".." ? "index" : basename(path)}.js`) }
        : undefined,
    );
    // `expect.ts` uses the comparison of Vitest, and not the messages that Vitest makes with these.
    onResolve({ filter: /^(chai|tinyrainbow|@vitest\/spy|@vitest\/utils\/(diff|display|error))$/ }, ({ path }) => ({ path, namespace: "unused" }));
    onLoad({ filter: /.*/, namespace: "unused" }, () => ({ contents: "module.exports = {};", loader: "js" }));
    onLoad({ filter: /[\\/](query-core[\\/]build|query-core[\\/]src|query-test-utils|@vitest[\\/]expect[\\/]dist)[\\/].*\.[jt]sx?$/ }, async ({ path }) => {
      const { code } = await transform(readFileSync(path, "utf8"), {
        define,
        loader: path.endsWith("x") ? "tsx" : "ts",
        target: "esnext",
      });

      return {
        contents: `import { testWindow } from ${JSON.stringify(join(here, "browser.ts"))};\n${code}`,
        loader: "js",
        resolveDir: dirname(path),
      };
    });
  },
};

await buildForQml({ entry: join(here, "entry.ts"), outfile, plugins: [plugin] });

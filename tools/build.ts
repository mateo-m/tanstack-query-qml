import { cpSync, rmSync } from "node:fs";
import { join } from "node:path";

import { buildForQml } from "qml-modern-js";

const root = join(import.meta.dir, "..");
const folder = join(root, "tanstack-query");

rmSync(folder, { recursive: true, force: true });
cpSync(join(root, "qml"), folder, { recursive: true });
cpSync(join(root, "LICENSE"), join(folder, "LICENSE"));

const code = await buildForQml({
  entry: join(root, "src/query-core.ts"),
  outfile: join(folder, "query-core.mjs"),
});

console.log(`Wrote tanstack-query (query-core.mjs: ${Math.round(code.length / 1024)} KB)`);

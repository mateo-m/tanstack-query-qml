import { advanceTimersByTime, advanceTimersByTimeAsync, useFakeTimers, useRealTimers } from "./browser.ts";
import { takeFailures } from "./expect.ts";
import { fn, restoreAllMocks, spyOn } from "./mocks.ts";

export { expect } from "./expect.ts";

/** The part of Vitest that TanStack's tests use, for an engine that cannot run Vitest. */
export const vi = {
  advanceTimersByTime,
  advanceTimersByTimeAsync,
  fn,
  mocked: <Value>(value: Value) => value,
  resetModules: () => undefined,
  restoreAllMocks,
  spyOn,
  useFakeTimers,
  useRealTimers,
};

/** Checks of types. The compiler of TanStack does these, and they do nothing in a run. */
export const assertType = () => undefined;

const typeChecks: () => unknown = new Proxy(() => typeChecks, { get: () => typeChecks });

export const expectTypeOf = typeChecks;

type Step = () => unknown;

type Context = { readonly onTestFinished: (run: Step) => void };

type Suite = { readonly name: string; readonly before: Step[]; readonly after: Step[] };

type Test = { readonly name: string; readonly suites: readonly Suite[]; readonly run: (context: Context) => unknown };

let suites: readonly Suite[] = [{ name: "", before: [], after: [] }];

const tests: Test[] = [];

const getSuite = () => suites[suites.length - 1] as Suite;

export function describe(name: string, run: () => void) {
  const outer = suites;

  suites = [...outer, { name, before: [], after: [] }];
  run();
  suites = outer;
}

export function it(name: string, run: Test["run"]) {
  tests.push({ name: [...suites.slice(1).map((suite) => suite.name), name].join(" > "), suites, run });
}

export { it as test };

export const beforeEach = (run: Step) => void getSuite().before.push(run);

export const afterEach = (run: Step) => void getSuite().after.push(run);

async function runTest({ suites, run }: Test) {
  const last: Step[] = [];
  const failures: unknown[] = [];

  const tryStep = async (step: Step) => {
    try {
      await step();
    } catch (error) {
      failures.push(error);
    }
    failures.push(...(await takeFailures()));
  };

  await takeFailures();
  restoreAllMocks();
  await tryStep(async () => {
    for (const { before } of suites) for (const step of before) await step();
    await run({ onTestFinished: (step) => void last.push(step) });
  });
  for (const { after } of [...suites].reverse()) for (const step of [...after].reverse()) await tryStep(step);
  for (const step of last) await tryStep(step);

  return failures;
}

export type Result = { readonly name: string; readonly failure: string | null };

const show = (error: unknown) => (error instanceof Error ? `${error.name}: ${error.message}` : String(error));

export async function runTests(finish: (results: string) => void) {
  const results: Result[] = [];

  for (const test of tests) {
    const failures = await runTest(test);

    results.push({ name: test.name, failure: failures.length === 0 ? null : show(failures[0]) });
  }

  finish(JSON.stringify(results));
}

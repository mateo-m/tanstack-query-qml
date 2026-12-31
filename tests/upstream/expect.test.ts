import { expect, test } from "bun:test";

import { expect as own, takeFailures } from "./expect.ts";
import { afterEach, it, runTests } from "./vitest.ts";

class Book {
  title = "Emma";
}

const passes = (check: () => void) => {
  try {
    check();

    return true;
  } catch {
    return false;
  }
};

// The comparison is Vitest's own. So this shows only that each check gives it the right rules.
test.each([
  { name: "a missing key", value: { a: 1, b: undefined }, expected: { a: 1 }, toEqual: true, toStrictEqual: false, toMatchObject: true },
  { name: "another class", value: new Book(), expected: { title: "Emma" }, toEqual: true, toStrictEqual: false, toMatchObject: true },
  { name: "one more key", value: { a: 1, b: 2 }, expected: { a: 1 }, toEqual: false, toStrictEqual: false, toMatchObject: true },
  { name: "a hole", value: Array(1), expected: [undefined], toEqual: true, toStrictEqual: false, toMatchObject: true },
  { name: "a matcher", value: { a: "x" }, expected: { a: own.any(String) }, toEqual: true, toStrictEqual: true, toMatchObject: true },
  { name: "another value", value: { a: 1 }, expected: { a: 2 }, toEqual: false, toStrictEqual: false, toMatchObject: false },
])("$name", ({ value, expected, ...answers }) => {
  for (const name of ["toEqual", "toStrictEqual", "toMatchObject"] as const) {
    expect({ name, passes: passes(() => own(value)[name](expected)) }).toEqual({ name, passes: answers[name] });
    expect({ name, passes: passes(() => own(value).not[name](expected)) }).toEqual({ name, passes: !answers[name] });
  }
});

test("a failed check counts when nothing waits for it", async () => {
  own(Promise.reject(new Error("no"))).rejects.toThrow("yes").catch(() => undefined);
  own(Bun.sleep(5)).resolves.toBe(1).catch(() => undefined);
  expect(await takeFailures()).toHaveLength(2);
});

test("the first failure of a test counts, also when it comes after the test", async () => {
  let isLate = false;

  afterEach(() => {
    if (!isLate) throw new Error("after");
    own(Promise.resolve(1)).resolves.toBe(2).catch(() => undefined);
  });
  it("breaks in its body", () => {
    throw new Error("body");
  });
  it("breaks in a check after it", () => {
    isLate = true;
  });

  const results = await new Promise<string>((resolve) => void runTests(resolve));

  expect(JSON.parse(results)).toEqual([
    { name: "breaks in its body", failure: "Error: body" },
    { name: "breaks in a check after it", failure: "Error: toBe: got 1, expected [2]" },
  ]);
});

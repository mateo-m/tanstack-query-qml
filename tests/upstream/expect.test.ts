import { expect, test } from "bun:test";

import {
  arrayBufferEquality,
  equals,
  iterableEquality,
  sparseArrayEquality,
  subsetEquality,
  typeEquality,
} from "@vitest/expect";

import { expect as own, takeFailures } from "./expect.ts";

const mark = Symbol("mark");

const createError = (message: string, more: object = {}) => Object.assign(new Error(message), more);

const values: Record<string, () => unknown> = {
  "a hole": () => Array(1),
  "an undefined item": () => [undefined],
  "an item": () => [17],
  "no items": () => [],
  "an undefined key": () => ({ name: undefined }),
  "no keys": () => ({}),
  "a key": () => ({ name: "Emma" }),
  "two keys": () => ({ name: "Emma", age: 3 }),
  "a symbol key": () => ({ [mark]: 1 }),
  "another symbol value": () => ({ [mark]: 2 }),
  "an error": () => createError("no"),
  "another error": () => createError("yes"),
  "an error with a code": () => createError("no", { code: 1 }),
  "another code": () => createError("no", { code: 2 }),
  "another type of error": () => new TypeError("no"),
  "the name of another type": () => createError("no", { name: "TypeError" }),
  "a pattern": () => /x/,
  "another pattern": () => /y/,
  "a pattern with a flag": () => /x/i,
  "a number object": () => Object(1),
  "another number object": () => Object(2),
  "a text object": () => Object("a"),
  "another text object": () => Object("b"),
  "a buffer": () => new Uint8Array([1]).buffer,
  "another buffer": () => new Uint8Array([2]).buffer,
  "typed numbers": () => new Uint8Array([1]),
  "other typed numbers": () => new Uint8Array([2]),
  "an item and a key": () => Object.assign([17], { name: "Emma" }),
  "an item and another key": () => Object.assign([17], { name: "Anne" }),
  "a set": () => new Set([1]),
  "another set": () => new Set([2]),
  "a map": () => new Map([["a", 1]]),
  "a date": () => new Date(1),
  "another date": () => new Date(2),
  zero: () => 0,
  "minus zero": () => -0,
  "not a number": () => NaN,
  null: () => null,
  undefined: () => undefined,
};

const passes = (check: () => void) => {
  try {
    check();

    return true;
  } catch {
    return false;
  }
};

/** How Vitest compares in each of these checks. */
const comparisons = {
  toEqual: (one: unknown, other: unknown) => equals(one, other, [iterableEquality]),
  toStrictEqual: (one: unknown, other: unknown) =>
    equals(one, other, [iterableEquality, typeEquality, sparseArrayEquality, arrayBufferEquality], true),
  toMatchObject: (one: unknown, other: unknown) => equals(one, other, [iterableEquality, subsetEquality]),
};

for (const name of ["toEqual", "toStrictEqual", "toMatchObject"] as const) {
  test(`${name} refuses all that Vitest refuses`, () => {
    const accepted: string[] = [];

    for (const [one, createOne] of Object.entries(values)) {
      for (const [other, createOther] of Object.entries(values)) {
        if (!passes(() => own(createOne())[name](createOther()))) continue;
        if (!comparisons[name](createOne(), createOther())) accepted.push(`${one}, ${other}`);
      }
    }

    expect(accepted).toEqual([]);
  });
}

test("a failed check counts when nothing waits for it", async () => {
  own(Promise.reject(new Error("no"))).rejects.toThrow("yes").catch(() => undefined);
  own(Bun.sleep(5)).resolves.toBe(1).catch(() => undefined);
  expect(await takeFailures()).toHaveLength(2);
});

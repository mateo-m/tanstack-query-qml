import type { Mock } from "./mocks.ts";

/** A value that decides itself what it is equal to, such as `expect.any(String)`. */
class Matcher {
  constructor(
    readonly name: string,
    readonly matches: (value: unknown) => boolean,
  ) {}
}

type Mode = "equal" | "strict" | "subset";

const isObject = (value: unknown): value is Record<PropertyKey, unknown> => typeof value === "object" && value !== null;

const readTag = (value: unknown) => Object.prototype.toString.call(value);

const readKeys = (value: Record<PropertyKey, unknown>, mode: Mode): PropertyKey[] =>
  [
    ...Object.keys(value),
    ...Object.getOwnPropertySymbols(value).filter((key) => Object.prototype.propertyIsEnumerable.call(value, key)),
  ].filter((key) => mode === "strict" || value[key] !== undefined);

/** `subset` is the comparison of `toMatchObject`: an object can have more keys than the expected one. */
function isEqual(value: unknown, expected: unknown, mode: Mode, open: [unknown, unknown][] = []): boolean {
  if (expected instanceof Matcher) return expected.matches(value);
  if (value instanceof Matcher) return value.matches(expected);
  if (Object.is(value, expected)) return true;
  if (!isObject(value) || !isObject(expected) || readTag(value) !== readTag(expected)) return false;
  // Two values that point to themselves are equal when no other part is different.
  if (open.some(([one, other]) => one === value && other === expected)) return true;

  const compare = (one: unknown, other: unknown) => isEqual(one, other, mode, [...open, [value, expected]]);

  if (value instanceof Date && expected instanceof Date) return Object.is(value.getTime(), expected.getTime());

  if (value instanceof RegExp && expected instanceof RegExp) return String(value) === String(expected);

  // `new Number(1)`, `new String("a")` and `new Boolean(true)`.
  if (/^\[object (Number|String|Boolean)\]$/.test(readTag(value)) && !Object.is(value.valueOf(), expected.valueOf())) return false;

  if (value instanceof ArrayBuffer && expected instanceof ArrayBuffer) {
    return compare([...new Uint8Array(value)], [...new Uint8Array(expected)]);
  }

  if (value instanceof Error && expected instanceof Error) {
    if (value.name !== expected.name || value.message !== expected.message || !compare(value.cause, expected.cause)) return false;
  }

  const mustHaveOneType = mode === "strict" || value instanceof Error;

  if (mustHaveOneType && Object.getPrototypeOf(value) !== Object.getPrototypeOf(expected)) return false;
  if (value instanceof Set && expected instanceof Set) return compare([...value], [...expected]);
  if (value instanceof Map && expected instanceof Map) return compare([...value], [...expected]);

  if (Array.isArray(value) && value.length !== expected.length) return false;

  if (mode === "subset" && !Array.isArray(value)) {
    return readKeys(expected, "strict").every((key) => key in value && compare(value[key], expected[key]));
  }

  const keys = readKeys(expected, mode);

  return readKeys(value, mode).length === keys.length && keys.every((key) => key in value && compare(value[key], expected[key]));
}

function show(value: unknown) {
  const open = new Set<unknown>();

  const text = JSON.stringify(value, (_, part: unknown) => {
    if (part instanceof Matcher) return `<${part.name}>`;
    if (part instanceof Error) return `<${part.name}: ${part.message}>`;
    if (part === undefined || typeof part === "function") return `<${typeof part}>`;
    if (!isObject(part)) return part;
    if (open.has(part)) return "<seen>";
    open.add(part);

    return part;
  });

  return (text ?? String(value)).slice(0, 600);
}

const readCalls = (value: unknown) => (value as Mock).mock.calls;

type Check = (value: unknown, ...expected: never[]) => boolean;

function isThrown(value: unknown, expected?: string | RegExp) {
  const message = value instanceof Error ? value.message : String(value);

  if (expected === undefined) return true;

  return typeof expected === "string" ? message.includes(expected) : expected.test(message);
}

const checks = {
  toBe: (value, expected: unknown) => Object.is(value, expected),
  toBeDefined: (value) => value !== undefined,
  toBeUndefined: (value) => value === undefined,
  toBeTruthy: (value) => Boolean(value),
  toBeFalsy: (value) => !value,
  toBeGreaterThan: (value, limit: number) => (value as number) > limit,
  toBeInstanceOf: (value, type: new () => object) => value instanceof type,
  toContainEqual: (value, item: unknown) => (value as unknown[]).some((part) => isEqual(part, item, "equal")),
  toEqual: (value, expected: unknown) => isEqual(value, expected, "equal"),
  toStrictEqual: (value, expected: unknown) => isEqual(value, expected, "strict"),
  toMatchObject: (value, expected: unknown) => isEqual(value, expected, "subset"),
  toHaveLength: (value, length: number) => (value as unknown[]).length === length,
  toHaveBeenCalled: (value) => readCalls(value).length > 0,
  toHaveBeenCalledOnce: (value) => readCalls(value).length === 1,
  toHaveBeenCalledTimes: (value, times: number) => readCalls(value).length === times,
  toHaveBeenCalledWith: (value, ...values: unknown[]) => readCalls(value).some((call) => isEqual(call, values, "equal")),
  toHaveBeenLastCalledWith: (value, ...values: unknown[]) => isEqual(readCalls(value).slice(-1)[0], values, "equal"),
  toHaveBeenNthCalledWith: (value, position: number, ...values: unknown[]) =>
    isEqual(readCalls(value)[position - 1], values, "equal"),
} satisfies Record<string, Check>;

type CheckName = keyof typeof checks;

type Checks<Answer> = Record<CheckName | "toThrow", (...expected: unknown[]) => Answer>;

export type Expectation = Checks<void> & {
  readonly not: Checks<void>;
  readonly resolves: Checks<Promise<void>>;
  readonly rejects: Checks<Promise<void>>;
};

function runCheck(name: CheckName | "toThrow", value: unknown, expected: unknown[], isWanted: boolean) {
  const isGood =
    name === "toThrow"
      ? isThrown(value, expected[0] as string | RegExp | undefined)
      : (checks[name] as (...values: unknown[]) => boolean)(value, ...expected);

  if (isGood === isWanted) return;

  const seen = value !== null && typeof value === "function" && "mock" in value ? readCalls(value) : value;

  throw new Error(`${isWanted ? "" : "not "}${name}: got ${show(seen)}, expected ${show(expected)}`);
}

const createChecks = <Answer>(run: (name: CheckName | "toThrow", expected: unknown[]) => Answer) =>
  Object.fromEntries(
    [...(Object.keys(checks) as CheckName[]), "toThrow" as const].map((name) => [name, (...expected: unknown[]) => run(name, expected)]),
  ) as Checks<Answer>;

/** Call a function for `toThrow`. The other checks take the value itself. */
function runValue(name: CheckName | "toThrow", value: unknown, expected: unknown[], isWanted: boolean) {
  if (name !== "toThrow") {
    runCheck(name, value, expected, isWanted);

    return;
  }

  try {
    (value as () => void)();
  } catch (error) {
    runCheck(name, error, expected, isWanted);

    return;
  }

  if (isWanted) throw new Error("toThrow: the function did not throw");
}

type Failure = { readonly error: unknown };

const open: Promise<Failure | null>[] = [];

/** A test can forget to wait for a check. Vitest reports its failure also then. */
function keepFailure(check: Promise<void>) {
  open.push(check.then(() => null, (error: unknown) => ({ error })));

  return check;
}

/** Waits for the checks of `resolves` and `rejects` since the last call, and gives their failures. */
export async function takeFailures() {
  const failures: unknown[] = [];

  // A check that ends can start another one.
  while (open.length > 0) for (const failure of await Promise.all(open.splice(0))) if (failure) failures.push(failure.error);

  return failures;
}

export const expect = Object.assign(
  (value: unknown): Expectation => ({
    ...createChecks((name, expected) => runValue(name, value, expected, true)),
    not: createChecks((name, expected) => runValue(name, value, expected, false)),
    resolves: createChecks((name, expected) =>
      keepFailure((value as Promise<unknown>).then((answer) => runCheck(name, answer, expected, true))),
    ),
    rejects: createChecks((name, expected) =>
      keepFailure(
        (value as Promise<unknown>).then(
          (answer) => {
            throw new Error(`rejects: the promise gave ${show(answer)}`);
          },
          (error: unknown) => runCheck(name, error, expected, true),
        ),
      ),
    ),
  }),
  {
    any: (type: { readonly name?: string } & (new () => object)) =>
      new Matcher("any", (value) => (value !== null && value !== undefined && Object(value) instanceof type)),
    arrayContaining: (items: unknown[]) =>
      new Matcher("arrayContaining", (value) => Array.isArray(value) && items.every((item) => value.some((part) => isEqual(part, item, "equal")))),
    objectContaining: (part: Record<string, unknown>) =>
      new Matcher("objectContaining", (value) => isObject(value) && Object.keys(part).every((key) => key in value && isEqual(value[key], part[key], "equal"))),
    stringContaining: (text: string) => new Matcher(text, (value) => typeof value === "string" && value.includes(text)),
    stringMatching: (pattern: RegExp) => new Matcher(String(pattern), (value) => typeof value === "string" && pattern.test(value)),
  },
);

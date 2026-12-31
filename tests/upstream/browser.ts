type Run = (...values: never[]) => unknown;

type Timer = { readonly id: number; at: number; readonly run: () => void; readonly every?: number };

/** A browser has these globals and QML does not. TanStack's tests read them, replace them, and move their clock. */
class Page {
  #listeners = new Map<string, Set<Run>>();

  addEventListener(type: string, listener: Run) {
    this.#listeners.set(type, (this.#listeners.get(type) ?? new Set()).add(listener));
  }

  removeEventListener(type: string, listener: Run) {
    this.#listeners.get(type)?.delete(listener);
  }

  dispatchEvent(event: { readonly type: string }) {
    for (const listener of [...(this.#listeners.get(event.type) ?? [])]) (listener as (value: object) => void)(event);
  }
}

export class Event {
  constructor(readonly type: string) {}
}

/** Vitest compares the errors in such an error. Neither version of Qt has this class, so no error in a test is one. */
class AggregateError extends Error {}

let fakeNow: number | undefined;
let isInTick = false;
let lastId = 0;
let timers: Timer[] = [];

const isFake = () => fakeNow !== undefined;

const readNow = () => fakeNow ?? Date.now();

function addTimer(run: () => void, delay = 0, isRepeated = false) {
  const id = ++lastId;
  // As in Vitest, a timer of 0 ms that starts in a tick runs 1 ms later.
  const wait = Math.max(0, delay) || (isInTick ? 1 : 0);

  timers.push({ id, at: readNow() + wait, run, ...(isRepeated && { every: Math.max(1, delay) }) });

  return id;
}

const removeTimer = (id: number | undefined) => {
  timers = timers.filter((timer) => timer.id !== id);
};

const realIntervals = new Map<number, ReturnType<typeof setTimeout>>();

export const testWindow = Object.assign(new Page(), {
  AggregateError,
  Event,
  now: readNow,
  queueMicrotask: (run: () => void) => void Promise.resolve().then(run),
  nodeEnv: "test",
  nodeProcess: { on() {}, off() {} },
  console: { log() {}, warn() {}, error() {} },
  document: { visibilityState: "visible" },
  navigator: { onLine: true },
  window: undefined as unknown,
  setTimeout: (run: Run, delay?: number, ...values: never[]) =>
    isFake() ? addTimer(() => run(...values), delay) : setTimeout(() => run(...values), delay),
  clearTimeout: (id?: number) => (isFake() ? removeTimer(id) : clearTimeout(id)),
  setInterval: (run: Run, delay?: number, ...values: never[]) => {
    if (isFake()) return addTimer(() => run(...values), delay, true);

    const id = ++lastId;
    const wait = () => {
      realIntervals.set(id, setTimeout(() => (wait(), run(...values)), delay));
    };

    wait();

    return id;
  },
  clearInterval: (id = 0) => {
    if (isFake()) return removeTimer(id);
    clearTimeout(realIntervals.get(id));
    realIntervals.delete(id);
  },
});

testWindow.window = testWindow;

export function useFakeTimers() {
  timers = [];
  fakeNow = Date.now();
}

export function useRealTimers() {
  timers = [];
  fakeNow = undefined;
}

/** Remove the next timer up to `end`, and move the clock to it. */
function takeTimer(end: number) {
  const next = timers.reduce<Timer | undefined>(
    (first, timer) => (timer.at <= end && (first === undefined || timer.at < first.at) ? timer : first),
    undefined,
  );

  if (next === undefined) return undefined;
  fakeNow = Math.max(readNow(), next.at);
  if (next.every === undefined) removeTimer(next.id);
  else next.at += next.every;

  return next;
}

export function advanceTimersByTime(ms: number) {
  const end = readNow() + ms;

  isInTick = true;

  try {
    for (let timer = takeTimer(end); timer !== undefined; timer = takeTimer(end)) timer.run();
  } finally {
    isInTick = false;
  }

  fakeNow = end;
}

/** Qt can run a timer between two promises. So this waits for promises, which run in their order, and not for a timer. No chain in TanStack Query is as long. */
async function settlePromises() {
  for (let step = 0; step < 100; step++) await Promise.resolve();
}

export async function advanceTimersByTimeAsync(ms: number) {
  await settlePromises();

  const end = readNow() + ms;

  isInTick = true;

  try {
    for (let timer = takeTimer(end); timer !== undefined; timer = takeTimer(end)) {
      timer.run();
      await settlePromises();
    }
  } finally {
    isInTick = false;
  }

  fakeNow = end;
}

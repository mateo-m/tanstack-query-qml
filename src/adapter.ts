import { noop } from "@tanstack/query-core";

type Result = Record<string, unknown>;

type Observer = {
  readonly options: { readonly experimental_prefetchInRender?: boolean };
  readonly getCurrentResult: () => Result;
  readonly getCurrentQuery: () => { readonly promise?: Promise<unknown> };
  readonly hasListeners: () => boolean;
  readonly setOptions: (options: Options) => void;
  readonly subscribe: (listener: () => void) => () => void;
  readonly updateResult: () => void;
  readonly destroy?: () => void;
  readonly reset: () => void;
} & Record<string, (...args: readonly unknown[]) => unknown>;

type Options = { readonly subscribed?: boolean };

type Client = { readonly mount: () => void; readonly unmount: () => void };

/** The QML component of the app. */
type Component = {
  readonly client: Client;
  readonly options: Options;
  observer: Observer;
} & Result;

type ObserverType = new (client: Client, options: Options) => Observer;

/** The QML object that knows when Qt deletes the component. `owner` is then null. */
type Link = { readonly owner: Component | null; since: number; readonly applyLater: () => void };

type Call = {
  readonly name: string;
  readonly args: readonly unknown[];
  readonly resolve: (answer: unknown) => void;
  readonly reject: (error: unknown) => void;
};

/**
 * Connects one component to its observer.
 *
 * An app can remove a component in the middle of any call. Code in a QML file stops to work at that moment, and this code does not.
 */
export class Adapter {
  private readonly link: Link;
  private readonly Type: ObserverType;
  private client: Client | undefined;
  private options: Options | undefined;
  private applied: { readonly client?: Client; readonly options?: Options } = {};
  private observer: Observer | null = null;
  private release: (() => void) | null = null;
  private isStarted = false;
  private isApplying = false;
  /** The observer has a result that the app did not get, because a change was on its way. */
  private isBehind = false;
  /** The calls of the app that wait for a change, in their order. */
  private readonly calls: Call[] = [];

  constructor(link: Link, Type: ObserverType) {
    this.link = link;
    this.Type = Type;
  }

  start() {
    this.isStarted = true;
    if (this.link.owner) this.link.since = 0;
    this.apply();
  }

  /** The app gave the component a new client or new options. */
  change() {
    this.read();
    if (this.isStarted) this.link.applyLater();
  }

  /** QML changes `client` and `options` one after the other, so a call in the middle of a change waits until the app is done, and then uses the new values. */
  call(name: string, args: readonly unknown[]) {
    if (this.calls.length > 0 || this.isApplying || this.isChanged()) {
      return new Promise((resolve, reject) => {
        this.calls.push({ name, args, resolve, reject });
        if (this.calls.length === 1) this.runCallsLater();
      });
    }

    // The list has the call while it runs, so a call that it causes comes after it.
    this.calls.push({ name, args, resolve: noop, reject: noop });
    try {
      return this.run(name, args);
    } finally {
      this.calls.shift();
      if (this.calls.length > 0) this.runCallsLater();
    }
  }

  /** As in the adapters of TanStack Query, only `mutateAsync` gives the error to its caller. */
  mutate(args: readonly unknown[]) {
    Promise.resolve(this.call("mutate", args)).catch(noop);
  }

  /** QML changes `client` and `options` one after the other, and the library can call the app in the middle of a change. So the changes wait, and this function then uses all of them at once. */
  apply() {
    if (this.isApplying) return;
    // The app can take a change back before it happens here.
    if (!this.isChanged()) {
      if (this.isBehind) this.show();

      return;
    }

    const last = this.applied;
    const client = this.client as Client;
    const options = this.options as Options;
    const isListening = options.subscribed !== false;
    let isDone = false;

    this.isApplying = true;
    this.applied = { client, options };
    try {
      // With a subscription, new options can start a request.
      if (last.client !== client || !isListening) this.close();
      if (this.observer && last.client === client) this.observer.setOptions(options);
      else this.observer = new this.Type(client, options);
      if (this.link.owner) this.link.owner.observer = this.observer;
      if (this.link.owner && isListening) this.open(client, this.observer);
      isDone = true;
    } finally {
      this.isApplying = false;
      // An error in code of the app stops the change in the middle, so the next change or call starts from the beginning.
      if (!isDone) this.applied = {};
    }
    this.listen();
  }

  close() {
    const release = this.release;

    this.release = null;
    release?.();
  }

  private open(client: Client, observer: Observer) {
    if (this.release) return;
    let unsubscribe: (() => void) | null = null;

    this.release = () => {
      try {
        // Without this function, an error in code of the app stopped `subscribe` in the middle.
        if (unsubscribe) unsubscribe();
        else observer.destroy?.();
      } finally {
        client.unmount();
      }
    };
    client.mount();
    try {
      unsubscribe = observer.subscribe(this.listen);
    } finally {
      if (!unsubscribe) this.close();
    }
    // The app can delete the component while the library subscribes.
    if (!this.link.owner) this.close();
  }

  /** Keeps the newest values, because a deleted component does not have them any more. */
  private read() {
    const { owner } = this.link;

    if (!owner) return;
    this.client = owner.client;
    this.options = owner.options;
  }

  private isChanged() {
    this.read();

    return this.applied.client !== this.client || this.applied.options !== this.options;
  }

  private run(name: string, args: readonly unknown[]) {
    const observer = this.observer as Observer;
    const answer = observer[name]?.(...args);

    // The component is gone. The cache keeps a mutation as long as it has an observer.
    if (name === "mutate" && !observer.hasListeners()) observer.reset();

    return answer;
  }

  private runCallsLater() {
    Promise.resolve().then(() => this.runCalls());
  }

  private runCalls() {
    while (this.calls.length > 0) {
      try {
        this.start();
      } catch (error) {
        this.calls.shift()?.reject(error);
        continue;
      }
      // The app changed something again in the middle of the change.
      if (this.isChanged()) return this.runCallsLater();

      // The call stays first in the list while it runs, so a call that it causes comes after the others.
      const [{ name, args, resolve, reject }] = this.calls as [Call];

      try {
        resolve(this.run(name, args));
      } catch (error) {
        reject(error);
      }
      this.calls.shift();
    }
  }

  /** The library calls this in the middle of its own work, also during `apply`. A result that belongs to an old client or old options must not reach the app. */
  private readonly listen = () => {
    if (this.isApplying || this.isChanged()) this.isBehind = true;
    else this.show();
  };

  private show(): void {
    const { owner } = this.link;

    if (!owner) return;

    const observer = this.observer as Observer;
    const result = observer.getCurrentResult();

    this.isBehind = false;
    if (result.isLoading && result.isFetching && observer.options.experimental_prefetchInRender) finishPromise(observer);

    // The functions of the observer are functions of the components, so that the app can call them before this object starts. In Qt 6, a component that goes away cannot give them any more.
    const names = Object.keys(result)
      .filter((name) => !(name in observer) && !Object.is(owner[name], result[name]))
      .sort((one, other) => rank(one, result[one]) - rank(other, result[other]));

    for (const name of names) {
      owner[name] = result[name];
      // A handler of the app can change the options or the result, or delete the component.
      if (!this.link.owner) return;
      if (this.isChanged()) {
        this.isBehind = true;

        return;
      }
      if (observer.getCurrentResult() !== result) return this.show();
    }
  }
}

/** Each property changes alone. This sequence keeps a binding such as `isSuccess ? data.name : ""` correct after each change. */
function rank(name: string, value: unknown) {
  if (/^(is|has|status$|fetchStatus$)/.test(name)) return value === false ? 2 : 1;

  return value === null || value === undefined ? 3 : 0;
}

/** As in the adapter for React, `promise` of a query gets its result also when the component is gone. */
function finishPromise(observer: Observer) {
  const update = () => observer.updateResult();
  const query = observer.getCurrentQuery();

  // The library calls this before the query has its promise.
  Promise.resolve().then(() => query.promise?.then(update, update));
}

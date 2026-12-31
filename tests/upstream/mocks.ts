type Run = (...values: never[]) => unknown;

export type Mock = Run & {
  readonly mock: { calls: unknown[][]; results: { readonly type: "return" | "throw"; readonly value: unknown }[] };
  readonly mockClear: () => Mock;
  readonly mockRestore: () => void;
  readonly mockImplementation: (run: Run) => Mock;
  readonly mockReturnValue: (value: unknown) => Mock;
  readonly mockResolvedValue: (value: unknown) => Mock;
};

const spies = new Set<Mock>();

export function fn(first?: Run, restore: () => void = () => undefined): Mock {
  const mock: Mock["mock"] = { calls: [], results: [] };
  let run = first;

  const create = (next: Run) => {
    run = next;

    return mocked;
  };

  const mocked: Mock = Object.assign(
    function (this: unknown, ...values: never[]) {
      mock.calls.push(values);

      try {
        const value = run?.apply(this, values);

        mock.results.push({ type: "return", value });

        return value;
      } catch (error) {
        mock.results.push({ type: "throw", value: error });
        throw error;
      }
    },
    {
      mock,
      mockClear: () => {
        mock.calls = [];
        mock.results = [];

        return mocked;
      },
      mockRestore: () => {
        run = first;
        spies.delete(mocked);
        restore();
      },
      mockImplementation: create,
      mockReturnValue: (value: unknown) => create(() => value),
      mockResolvedValue: (value: unknown) => create(() => Promise.resolve(value)),
    },
  );

  return mocked;
}

/** Qt 5.15 cannot change a property to a getter. So a spy on a getter writes the value of its function to the property. */
function spyOnGetter(target: Record<string, unknown>, name: string) {
  const first = target[name];

  const spy = fn(undefined, () => {
    target[name] = first;
  });

  const write = (run: Run) => {
    target[name] = run();

    return spy;
  };

  return Object.assign(spy, {
    mockImplementation: write,
    mockReturnValue: (value: unknown) => write(() => value),
  });
}

export function spyOn(object: object, name: string, access?: "get") {
  const target = object as Record<string, unknown>;

  const create = () => {
    if (access === "get") return spyOnGetter(target, name);

    const first = target[name] as Run;
    const isOwn = Object.prototype.hasOwnProperty.call(target, name);

    const spy = fn(first, () => {
      if (isOwn) target[name] = first;
      else delete target[name];
    });

    target[name] = spy;

    return spy;
  };

  const spy = create();

  spies.add(spy);

  return spy;
}

export function restoreAllMocks() {
  for (const spy of [...spies]) spy.mockRestore();
}

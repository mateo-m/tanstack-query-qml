import { environmentManager } from "@tanstack/query-core";

export * from "@tanstack/query-core";
export { Adapter } from "./adapter.ts";
export { fireHostTimer, installHostTimers } from "qml-modern-js/runtime";

// QML has no `window`, so TanStack Query thinks that it runs on a server. There it does not retry, and it ignores `refetchInterval` and `staleTime` timers.
environmentManager.setIsServer(() => false);

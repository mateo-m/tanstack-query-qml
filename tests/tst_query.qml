import QtQuick 2.15
import QtTest 1.15
import "../tanstack-query"
import "../tanstack-query/query-core.mjs" as QueryCore
import "server.js" as Server

Item {
    id: root

    property int calls: 0

    function read(context) {
        calls++;

        return new Promise(resolve => resolve({ name: context.queryKey[0], call: calls }));
    }

    Component {
        id: queries

        Query {
            // Each change of a property alone must keep this binding correct.
            property string shown: isPending ? "wait" : isError ? error.message : data.name
        }
    }

    Component { id: pages; InfiniteQuery {} }

    Component { id: mutations; Mutation {} }

    Component {
        id: accounts

        Item {
            id: page

            property var account
            property bool isOpen: false
            property var names: []

            // The bindings of `saver` and `reader` can still have the old account here.
            onAccountChanged: if (isOpen) Qt.callLater(save)

            function save() {
                saver.mutate(account.name);
                reader.refetch();
            }

            Mutation {
                id: saver

                client: page.account.client
                options: ({ mutationKey: ["account", page.account.name], mutationFn: (name, context) => { page.names = page.names.concat(`save ${name} ${context.mutationKey[1]}`); return name; } })
            }

            Query {
                id: reader

                client: page.account.client
                options: ({ queryKey: ["account", page.account.name], enabled: false, queryFn: ({ queryKey }) => { page.names = page.names.concat(`read ${queryKey[1]}`); return 1; } })
            }
        }
    }

    Component { id: providers; QueryClientProvider {} }

    Component { id: loaders; Loader {} }

    Component {
        id: switchers

        Query {
            property var next

            onIsFetchingChanged: client = next
        }
    }

    Component {
        id: savers

        Mutation {
            property var input
            property bool isReady: false

            client: input.client
            options: input.options
            onClientChanged: if (isReady) mutate("Emma")
        }
    }

    Component {
        id: named

        Query {
            property int start: 1
            property int calls: 2
            property int apply: 3
            property int show: 4
            property int subscription: 5
            property int applied: 6
            property string observerType: "user"
        }
    }

    Component {
        id: clocks

        Query {
            id: clock

            property int time: 0
            property int shown: 0
            property bool isDone: false
            // Each step of the event loop has a change, so there is never a quiet moment.
            property Timer timer: Timer {
                interval: 0
                running: true
                onTriggered: {
                    clock.isDone = clock.shown > 5;
                    if (clock.isDone) return;
                    clock.time++;
                    restart();
                }
            }

            onDataChanged: shown++
            options: ({ queryKey: ["time", time], initialData: time, enabled: false })
        }
    }

    Component {
        id: sessions

        Item {
            id: item

            property var session
            property var read

            Query { client: item.session.client; options: ({ queryKey: [item.session.key], queryFn: item.read }) }
        }
    }

    Component { id: owners; Item { Query { options: ({ queryKey: ["inside"], queryFn: root.read }) } } }

    Component {
        id: starters

        Item {
            property alias mutation: mutation

            Component.onCompleted: mutation.mutate("Emma")

            Mutation { id: mutation; options: ({ mutationFn: name => Promise.resolve(name) }) }
        }
    }

    Component {
        id: early

        Item {
            property var query: query
            property var list: list
            property var mutation: mutation
            property bool isAnswered: false

            Component.onCompleted: {
                query.refetch().then(result => isAnswered = result.data === "ready");
                list.fetchNextPage();
                mutation.reset();
            }

            Query { id: query; options: ({ queryKey: ["one"], queryFn: () => "ready", enabled: false }) }

            InfiniteQuery {
                id: list

                options: ({ queryKey: ["list"], queryFn: context => context.pageParam, enabled: false, initialPageParam: 1, getNextPageParam: page => page + 1, getPreviousPageParam: page => page - 1 })
            }

            Mutation { id: mutation; options: ({ mutationFn: name => Promise.resolve(name) }) }
        }
    }

    TestCase {
        name: "Query"

        function init() {
            // The objects of the last test go away in the next event loop. Before that, they would ask the new client for data.
            wait(0);
            QueryCore.onlineManager.setOnline(true);
            root.calls = 0;
            TanStackQuery.client = new QueryCore.QueryClient();
        }

        function createNamedClient(name) {
            const client = new QueryCore.QueryClient();

            client.name = name;

            return client;
        }

        function ask(options) { return createTemporaryObject(queries, root, { options: options }); }

        function test_shows_the_result() {
            const query = ask({ queryKey: ["books"], queryFn: root.read });

            compare(query.shown, "wait");
            verify(query.isFetching);
            tryCompare(query, "shown", "books");
            compare(query.status, "success");
            compare(query.fetchStatus, "idle");
            compare(query.data.call, 1);
        }

        function test_equal_keys_share_one_request() {
            const one = ask({ queryKey: ["books", { page: 1, sort: "name" }], queryFn: root.read });
            const other = ask({ queryKey: ["books", { sort: "name", page: 1 }], queryFn: root.read });

            tryCompare(one, "isSuccess", true);
            tryCompare(other, "isSuccess", true);
            compare(root.calls, 1);
            verify(one.data === other.data);
        }

        function test_fresh_data_needs_no_request() {
            const first = ask({ queryKey: ["books"], queryFn: root.read, staleTime: 60000 });

            tryCompare(first, "isSuccess", true);
            first.destroy();
            wait(20);
            const second = ask({ queryKey: ["books"], queryFn: root.read, staleTime: 60000 });

            compare(second.shown, "books");
            verify(!second.isFetching);
            compare(root.calls, 1);
        }

        function test_data_gets_stale() {
            const query = ask({ queryKey: ["books"], queryFn: root.read, staleTime: 80 });

            tryCompare(query, "isSuccess", true);
            verify(!query.isStale);
            tryCompare(query, "isStale", true);
        }

        function test_new_key_loads_again() {
            const query = ask({ queryKey: ["books"], queryFn: root.read });

            tryCompare(query, "shown", "books");
            query.options = { queryKey: ["films"], queryFn: root.read };
            tryCompare(query, "shown", "films");
        }

        function test_failure_then_retry() {
            const fail = () => { root.calls++; return Promise.reject(new Error("no network")); };
            const query = ask({ queryKey: ["books"], queryFn: fail, retry: 1, retryDelay: 200 });

            tryCompare(query, "failureCount", 1);
            compare(query.shown, "wait");
            tryCompare(query, "shown", "no network");
            compare(root.calls, 2);
            query.options = { queryKey: ["books"], queryFn: root.read };
            query.refetch();
            tryCompare(query, "shown", "books");
        }

        // On a server, TanStack Query does not retry. It must not think that QML is a server.
        function test_retries_by_default() {
            const query = ask({ queryKey: ["books"], queryFn: () => Promise.reject(new Error("no network")) });

            tryCompare(query, "failureCount", 1);
            wait(100);
            verify(query.isPending);
        }

        function test_refetch_interval() {
            const query = ask({ queryKey: ["books"], queryFn: root.read, refetchInterval: 30 });

            tryVerify(() => query.data && query.data.call >= 3);
            query.destroy();
            wait(60);
            const calls = root.calls;

            wait(120);
            compare(root.calls, calls);
        }

        function test_unused_data_goes_away() {
            const query = ask({ queryKey: ["books"], queryFn: root.read, gcTime: 50 });

            tryCompare(query, "isSuccess", true);
            wait(120);
            verify(TanStackQuery.client.getQueryData(["books"]) !== undefined);
            query.destroy();
            tryVerify(() => TanStackQuery.client.getQueryData(["books"]) === undefined);
        }

        function test_select_and_placeholder() {
            const query = ask({ queryKey: ["books"], queryFn: root.read, select: book => ({ name: book.name.toUpperCase() }), placeholderData: { name: "soon" } });

            compare(query.shown, "SOON");
            verify(query.isPlaceholderData);
            tryCompare(query, "shown", "BOOKS");
            verify(!query.isPlaceholderData);
        }

        function test_same_data_does_not_change_the_property() {
            const query = ask({ queryKey: ["books"], queryFn: () => Promise.resolve({ name: "books", list: [1, 2] }) });

            tryCompare(query, "isSuccess", true);
            changes.target = query;
            changes.clear();
            query.refetch();
            tryCompare(query, "isFetching", true);
            tryCompare(query, "isFetching", false);
            compare(changes.count, 0);
            changes.target = null;
        }

        function test_disabled() {
            const query = ask({ queryKey: ["books"], queryFn: root.read, enabled: false });

            wait(50);
            compare(root.calls, 0);
            verify(!query.isEnabled);
            query.options = { queryKey: ["books"], queryFn: root.read, enabled: true };
            tryCompare(query, "shown", "books");
        }

        // Nothing but the query itself keeps these objects alive.
        function test_an_object_without_a_parent() {
            const countObservers = () => TanStackQuery.client.getQueryCache().find({ queryKey: ["alone"] }).getObserversCount();

            changes.target = queries.createObject(null, { options: { queryKey: ["alone"], queryFn: root.read } });
            tryCompare(changes.target, "isSuccess", true);
            gc();
            wait(5);
            gc();
            compare(countObservers(), 1);
            changes.target.destroy();
            tryVerify(() => countObservers() === 0);
        }

        function test_an_object_without_a_parent_after_its_client() {
            const client = new QueryCore.QueryClient();

            queries.createObject(null, { client: client, options: { queryKey: ["alone"], enabled: false } });
            client.clear();
            gc();
            wait(5);
            gc();
        }

        // Qt destroys the item here in a garbage collection, where no code of the app can run.
        function test_a_parent_that_nobody_holds() {
            const cache = TanStackQuery.client.getQueryCache();

            owners.createObject(null);
            compare(cache.find({ queryKey: ["inside"] }).getObserversCount(), 1);
            tryVerify(() => { gc(); return cache.find({ queryKey: ["inside"] }).getObserversCount() === 0; });
        }

        function checkResult(object) {
            const result = object.observer.getCurrentResult();

            for (const name in result) if (typeof result[name] !== "function") verify(Object.is(object[name], result[name]), name);
        }

        function test_new_options_in_a_handler() {
            const query = ask({ queryKey: ["a"], enabled: false });

            query.dataChanged.connect(() => { if (query.data === 3) query.options = { queryKey: ["b"], enabled: false }; });
            TanStackQuery.client.setQueryData(["a"], 3);
            compare(query.data, 3);
            tryCompare(query, "data", undefined);
            compare(query.status, "pending");
            checkResult(query);
        }

        function test_functions_in_a_handler_use_the_newest_options() {
            const seen = [];
            const read = context => { seen.push(context.queryKey[0]); return context.queryKey[0]; };
            const query = ask({ queryKey: ["a"], enabled: false, queryFn: read });

            query.dataChanged.connect(() => {
                if (query.data !== "kept") return;
                query.options = { queryKey: ["c"], enabled: false, queryFn: read };
                query.refetch();
            });
            query.options = { queryKey: ["b"], enabled: false, queryFn: read, initialData: "kept" };
            tryCompare(query, "data", "c");
            compare(seen, ["c"]);
        }

        function test_mutation_in_a_handler_uses_the_newest_client() {
            const other = new QueryCore.QueryClient();
            const seen = [];
            const getOptions = name => ({ mutationKey: [name], mutationFn: (value, context) => { seen.push([context.client === other, name, value].join("/")); return value; } });
            const mutation = createTemporaryObject(mutations, root, { options: getOptions("first") });

            mutation.mutate(1);
            tryCompare(mutation, "isSuccess", true);
            mutation.isIdleChanged.connect(() => {
                if (!mutation.isIdle || mutation.client === other) return;
                mutation.client = other;
                mutation.options = getOptions("last");
                mutation.mutate(2);
            });
            mutation.options = getOptions("middle");
            tryVerify(() => seen.length === 2);
            compare(seen, ["false/first/1", "true/last/2"]);
        }

        function test_old_client_is_silent_after_a_change() {
            const clients = [new QueryCore.QueryClient(), new QueryCore.QueryClient()];
            const query = createTemporaryObject(queries, root, { client: clients[0], options: { queryKey: ["account"], initialData: "Alice", enabled: false } });
            const seen = [];

            clients[1].setQueryData(["account"], "Bob");
            query.dataChanged.connect(() => seen.push(query.data));
            query.client = clients[1];
            clients[0].setQueryData(["account"], "Alice again");
            tryCompare(query, "data", "Bob");
            compare(seen, ["Bob"]);
        }

        function test_reset_in_a_handler() {
            const mutation = createTemporaryObject(mutations, root, { options: { mutationFn: () => Promise.resolve(3) } });

            mutation.dataChanged.connect(() => { if (mutation.data === 3) mutation.reset(); });
            mutation.mutate();
            tryCompare(mutation, "isPending", true);
            tryCompare(mutation, "isIdle", true);
            checkResult(mutation);
        }

        function test_mutate_while_the_app_starts() {
            const item = createTemporaryObject(starters, root);

            tryCompare(item.mutation, "data", "Emma");
        }

        function test_functions_while_the_app_starts() {
            const item = createTemporaryObject(early, root);

            tryCompare(item, "isAnswered", true);
            compare(item.query.data, "ready");
            tryVerify(() => item.list.isSuccess);
            compare(item.list.data.pages, [1]);
            verify(item.mutation.isIdle);
        }

        function countObservers(clients) {
            return clients.map(client => client.getQueryCache().getAll().reduce((sum, query) => sum + query.getObserversCount(), 0));
        }

        function test_new_client_while_a_request_is_cancelled() {
            const clients = [new QueryCore.QueryClient(), new QueryCore.QueryClient(), new QueryCore.QueryClient()];

            const query = createTemporaryObject(queries, root, { client: clients[0], options: { queryKey: ["a"], queryFn: context => new Promise(() => {
                if (context.client === clients[0]) context.signal.addEventListener("abort", () => query.client = clients[2]);
            }) } });

            query.client = clients[1];
            tryVerify(() => countObservers(clients).join() === "0,0,1");
            clients[2].setQueryData(["a"], { name: "c" });
            tryCompare(query, "shown", "c");
            query.destroy();
            tryVerify(() => countObservers(clients).join() === "0,0,0");
        }

        function test_new_client_while_the_cache_gets_a_query() {
            const clients = [new QueryCore.QueryClient(), new QueryCore.QueryClient()];
            const query = createTemporaryObject(queries, root, { client: clients[0], options: { queryKey: ["a"], enabled: false } });

            clients[0].setQueryData(["b"], { name: "right" });
            clients[1].setQueryData(["b"], { name: "wrong" });
            const stop = clients[1].getQueryCache().subscribe(event => { if (event.type === "added") query.client = clients[0]; });

            query.client = clients[1];
            tryVerify(() => query.client === clients[0]);
            stop();
            query.options = { queryKey: ["b"], enabled: false };
            tryCompare(query, "shown", "right");
            compare(countObservers(clients), [1, 0]);
        }

        function test_new_options_while_the_cache_gets_a_query() {
            const query = createTemporaryObject(queries, root, { options: { queryKey: ["a"], enabled: false } });
            const client = new QueryCore.QueryClient();

            client.setQueryData(["b"], { name: "b" });
            const stop = client.getQueryCache().subscribe(event => { if (event.query.queryHash === "[\"a\"]") query.options = { queryKey: ["b"], enabled: false }; });

            query.client = client;
            tryCompare(query, "shown", "b");
            stop();
            compare(countObservers([client, TanStackQuery.client]), [1, 0]);
        }

        function test_options_without_a_subscription_ask_nothing_data() { return [{ tag: "same key", name: "a" }, { tag: "new key", name: "b" }]; }

        function test_options_without_a_subscription_ask_nothing(row) {
            const query = ask({ queryKey: ["a"], enabled: false });

            query.options = { queryKey: [row.name], queryFn: root.read, subscribed: false };
            wait(20);
            compare(root.calls, 0);
        }

        // Qt 6 does not write `-0` over `0` in a property.
        function test_complete_result_keeps_minus_zero() {
            const query = ask({ queryKey: ["a"], initialData: 0, structuralSharing: false, enabled: false });

            TanStackQuery.client.setQueryData(["a"], -1 / Infinity);
            compare(1 / query.observer.getCurrentResult().data, -Infinity);
        }

        // Lists the observers of each key, such as `a:0 b:1`.
        function readObservers(client) {
            return client.getQueryCache().getAll().map(query => query.queryKey[0] + ":" + query.getObserversCount()).join(" ");
        }

        function test_client_and_options_change_together() {
            const seen = [];
            const read = context => {
                seen.push(context.client.name + "/" + context.queryKey[0]);

                return "books";
            };
            const one = new QueryCore.QueryClient();
            const other = new QueryCore.QueryClient();

            one.name = "one";
            other.name = "other";
            const item = createTemporaryObject(sessions, root, { read: read, session: { client: one, key: "a" } });

            tryVerify(() => one.getQueryData(["a"]) === "books");
            item.session = { client: other, key: "b" };
            tryVerify(() => other.getQueryData(["b"]) === "books");
            wait(20);
            compare(seen, ["one/a", "other/b"]);
            compare(readObservers(one), "a:0");
        }

        function test_last_change_wins_while_the_cache_gets_a_query() {
            const query = ask({ queryKey: ["a"], enabled: false });
            const client = TanStackQuery.client;
            const stop = client.getQueryCache().subscribe(event => {
                if (event.type === "added" && event.query.queryKey[0] === "b") query.options = { queryKey: ["c"], enabled: false };
            });

            client.setQueryData(["c"], { name: "c" });
            query.options = { queryKey: ["b"], enabled: false };
            tryCompare(query, "shown", "c");
            stop();
            client.setQueryData(["b"], { name: "b" });
            wait(20);
            compare(query.shown, "c");
            compare(readObservers(client), "a:0 c:1 b:0");
        }

        function test_change_while_a_request_is_cancelled_data() {
            return [
                { tag: "new key", change: { queryKey: ["c"], enabled: false }, observers: "a:0 b:0 c:1" },
                { tag: "no subscription", change: { queryKey: ["b"], enabled: false, subscribed: false }, observers: "a:0 b:0" }
            ];
        }

        function test_change_while_a_request_is_cancelled(row) {
            const client = TanStackQuery.client;
            const query = ask({ queryKey: ["a"], queryFn: context => new Promise(() => {
                context.signal.addEventListener("abort", () => query.options = row.change);
            }) });

            query.options = { queryKey: ["b"], enabled: false };
            tryVerify(() => query.options === row.change);
            tryVerify(() => readObservers(client) === row.observers);
            query.destroy();
            tryVerify(() => !readObservers(client).includes("1"));
        }

        function test_change_while_the_subscription_opens_data() {
            return [
                { tag: "leaves for a new key", changes: [{ queryKey: ["b"], subscribed: false }], observers: "a:0 b:0" },
                { tag: "leaves and comes back", changes: [{ queryKey: ["a"], subscribed: false }, { queryKey: ["a"], enabled: false }], observers: "a:1" }
            ];
        }

        function test_change_while_the_subscription_opens(row) {
            const asked = [];
            const read = context => {
                asked.push(context.queryKey[0]);

                return new Promise(() => {});
            };
            const query = ask({ queryKey: ["a"], subscribed: false });
            let isFirst = true;

            query.isFetchingChanged.connect(() => {
                if (!isFirst || !query.isFetching) return;
                isFirst = false;
                for (const change of row.changes) query.options = Object.assign({ queryFn: read }, change);
            });
            query.options = { queryKey: ["a"], queryFn: read };
            tryVerify(() => !isFirst);
            tryVerify(() => readObservers(TanStackQuery.client) === row.observers);
            compare(asked, ["a"]);
        }

        function test_a_change_that_the_app_takes_back_keeps_new_results() {
            const client = TanStackQuery.client;
            const options = { queryKey: ["me"], enabled: false, initialData: "before" };
            const query = ask(options);

            query.client = new QueryCore.QueryClient();
            client.setQueryData(["me"], "Emma");
            query.client = client;
            tryCompare(query, "data", "Emma");

            query.options = { queryKey: ["you"], enabled: false };
            client.setQueryData(["me"], "Anne");
            query.options = options;
            tryCompare(query, "data", "Anne");
        }

        function test_a_change_back_in_a_handler_shows_the_rest_of_the_result() {
            const client = TanStackQuery.client;
            const query = ask({ queryKey: ["me"], enabled: false });

            query.dataChanged.connect(() => {
                query.client = new QueryCore.QueryClient();
                Qt.callLater(() => { query.client = client; });
            });
            client.setQueryData(["me"], "Emma");
            tryCompare(query, "status", "success");
            compare(query.data, "Emma");
        }

        function test_mutate_in_the_middle_of_a_change() {
            const saved = [];
            const name = client => ({ mutationKey: [client], mutationFn: value => { saved.push(client + " " + value); return value; } });
            const mutation = createTemporaryObject(mutations, root, { options: name("old") });
            const next = new QueryCore.QueryClient();
            const stop = next.getMutationCache().subscribe(event => {
                if (event.type !== "observerOptionsUpdated") return;
                stop();
                mutation.mutate("Emma");
            });

            mutation.client = next;
            mutation.options = name("new");
            tryCompare(mutation, "data", "Emma");
            compare(saved, ["new Emma"]);
            compare(next.getMutationCache().getAll().length, 1);
        }

        function test_refetch_in_the_middle_of_a_change() {
            const seen = [];
            const name = key => ({ queryKey: [key], enabled: false, queryFn: context => { seen.push(context.queryKey[0]); return key; } });
            const query = ask({ queryKey: ["first"], queryFn: context => new Promise(() => {
                context.signal.addEventListener("abort", () => {
                    query.options = name("last");
                    query.refetch();
                });
            }) });

            query.options = name("next");
            tryCompare(query, "data", "last");
            compare(seen, ["last"]);
        }

        function test_functions_wait_until_the_app_is_done() {
            const saved = [];
            const name = key => ({ mutationKey: [key], mutationFn: (value, context) => { saved.push(context.client.name + " " + key + " " + value); return value; } });
            const mutation = createTemporaryObject(savers, root, { input: { client: createNamedClient("old"), options: name("old") } });

            mutation.isReady = true;
            mutation.input = { client: createNamedClient("new"), options: name("new") };
            tryCompare(mutation, "data", "Emma");
            compare(saved, ["new new Emma"]);
        }

        function test_functions_in_the_middle_of_a_change_keep_their_order() {
            const saved = [];
            const next = new QueryCore.QueryClient();
            const mutation = createTemporaryObject(mutations, root, { options: { mutationFn: value => { saved.push(value); return value; } } });

            mutation.mutate("old");
            tryCompare(mutation, "data", "old");
            const stop = next.getMutationCache().subscribe(event => {
                if (event.type !== "observerOptionsUpdated") return;
                stop();
                mutation.mutate("first");
            });

            mutation.isIdleChanged.connect(() => { if (mutation.isIdle) mutation.mutate("second"); });
            mutation.client = next;
            tryCompare(saved, "length", 3);
            compare(saved, ["old", "first", "second"]);
            tryCompare(mutation, "data", "second");
        }

        function test_works_again_after_an_error_in_the_middle_of_a_change() {
            const next = createNamedClient("new");
            const seen = [];
            const query = ask({ queryKey: ["a"], queryFn: () => "a" });
            const options = { queryKey: ["b"], enabled: false, queryFn: context => { seen.push(context.client.name); return "b"; } };
            const stop = query.client.getQueryCache().subscribe(event => {
                if (event.type !== "observerRemoved") return;
                stop();
                throw new Error("stopped");
            });
            let message = "";

            query.client = next;
            query.options = options;
            query.refetch().catch(error => { message = error.message; });
            tryVerify(() => message === "stopped");
            query.refetch();
            tryCompare(query, "data", "b");
            compare(seen, ["new"]);
        }

        function test_an_error_while_the_subscription_opens_leaves_nothing_behind() {
            const next = new QueryCore.QueryClient();
            const query = queries.createObject(root, { options: { queryKey: ["a"], enabled: false } });
            const stop = next.getQueryCache().subscribe(event => {
                if (event.type !== "observerAdded") return;
                stop();
                throw new Error("stopped");
            });
            let message = "";

            query.client = next;
            query.refetch().catch(error => { message = error.message; });
            tryVerify(() => message === "stopped");
            query.destroy();
            tryVerify(() => countObservers([next]).join() === "0");
        }

        function test_an_error_while_the_subscription_opens_happens_once() {
            const next = new QueryCore.QueryClient();
            const query = createTemporaryObject(queries, root, { options: { queryKey: ["a"], enabled: false } });
            const seen = [];

            next.getQueryCache().subscribe(event => {
                if (event.type !== "observerAdded") return;
                seen.push("opened");
                if (seen.length === 1) throw new Error("stopped");
            });
            query.client = next;
            query.options = { queryKey: ["books"], queryFn: () => { seen.push("asked"); return "books"; } };
            query.refetch().catch(error => { seen.push(error.message); });
            tryVerify(() => seen.length >= 2);
            wait(100);
            compare(seen, ["opened", "stopped"]);
            query.refetch();
            tryCompare(query, "data", "books");
        }

        function test_a_cancelled_request_tells_its_listeners_in_their_order() {
            const seen = [];
            const late = () => seen.push("removed");
            const query = createTemporaryObject(queries, root, {
                options: {
                    queryKey: ["cancelled"],
                    queryFn: ({ signal }) => new Promise(() => {
                        signal.addEventListener("abort", () => { seen.push("first"); signal.removeEventListener("abort", late); });
                        signal.addEventListener("abort", late);
                        signal.onabort = () => seen.push("second");
                        signal.addEventListener("abort", { handleEvent: event => seen.push(event.target.reason.name) });
                    })
                }
            });

            tryCompare(query, "isFetching", true);
            query.client.cancelQueries({ queryKey: ["cancelled"] });
            compare(seen, ["first", "second", "AbortError"]);
        }

        function test_an_event_can_stop_the_other_listeners_of_a_cancelled_request() {
            const seen = [];
            let other;
            const create = (key, ask) => createTemporaryObject(queries, root, { options: { queryKey: [key], queryFn: ({ signal }) => new Promise(() => ask(signal)) } });
            const client = create("other", signal => { other = signal; }).client;

            create("stopped", signal => {
                signal.addEventListener("abort", () => seen.push("gone"), { signal: other });
                signal.addEventListener("abort", event => { seen.push("first"); event.stopImmediatePropagation(); });
                signal.addEventListener("abort", () => seen.push("second"));
            });
            client.cancelQueries({ queryKey: ["other"] });
            client.cancelQueries({ queryKey: ["stopped"] });
            compare(seen, ["first"]);
        }

        function test_a_save_that_a_save_causes_comes_after_it() {
            const saved = [];
            let release;
            const mutation = createTemporaryObject(mutations, root, { options: { mutationFn: value => { saved.push(value); return value === "one" ? new Promise(resolve => { release = resolve; }) : value; } } });

            mutation.isPendingChanged.connect(() => { if (mutation.isPending && mutation.variables === "one") mutation.mutate("two"); });
            mutation.mutate("one");
            tryCompare(saved, "length", 2);
            compare(saved, ["one", "two"]);
            release("one");
            tryCompare(mutation, "data", "two");
        }

        function test_functions_in_the_handler_of_their_own_input() {
            const first = TanStackQuery.client;
            const last = new QueryCore.QueryClient();
            const page = createTemporaryObject(accounts, root, { account: { client: first, name: "Ann" } });

            tryVerify(() => page.names.length === 0);
            page.isOpen = true;
            page.account = { client: last, name: "Bob" };
            tryVerify(() => page.names.length === 2);
            compare(page.names.slice().sort(), ["read Bob", "save Bob Bob"]);
            compare(first.getMutationCache().findAll({ mutationKey: ["account"] }).length, 0);
        }

        function test_a_save_that_removes_its_component_happens_once() {
            const saved = [];
            const mutation = mutations.createObject(root, { options: { mutationFn: value => value } });

            mutation.isPendingChanged.connect(() => mutation.destroy());
            mutation.options = { mutationFn: value => { saved.push(value); return value; } };
            mutation.mutate("one");
            mutation.mutate("two");
            tryVerify(() => saved.length >= 2);
            wait(100);
            compare(saved, ["one", "two"]);
        }

        function test_own_properties_of_the_app_keep_their_names() {
            const query = createTemporaryObject(named, root, { options: { queryKey: ["books"], queryFn: root.read } });

            tryCompare(query, "isSuccess", true);
            query.options = { queryKey: ["films"], queryFn: root.read };
            tryVerify(() => query.data && query.data.name === "films");
            compare(query.start + query.calls + query.apply + query.observerType, "6user");
        }

        function test_a_key_that_changes_all_the_time_shows_results_on_the_way() {
            const query = createTemporaryObject(clocks, root);

            tryCompare(query, "isDone", true, 20000);
            tryCompare(query, "data", query.time);
        }

        function test_functions_use_the_newest_options() {
            const asked = [];
            const read = context => asked.push(context.queryKey[0]);
            const query = ask({ queryKey: ["a"], queryFn: read, enabled: false });

            query.options = { queryKey: ["b"], queryFn: read, enabled: false };
            query.refetch();
            tryCompare(asked, "length", 1);
            compare(asked, ["b"]);
        }

        function test_new_client_in_a_handler() {
            const clients = [new QueryCore.QueryClient(), new QueryCore.QueryClient({ defaultOptions: { queries: { staleTime: 60000 } } })];

            clients[1].setQueryData(["a"], "b");
            const query = switchers.createObject(root, { client: clients[0], next: clients[1], options: { queryKey: ["a"], queryFn: () => new Promise(() => {}) } });

            tryCompare(query, "data", "b");
            compare(countObservers(clients), [0, 1]);
            checkResult(query);
            query.destroy();
            tryVerify(() => countObservers(clients).join() === "0,0");
        }

        function test_not_subscribed() {
            const options = { queryKey: ["books"], queryFn: root.read };
            const query = ask(Object.assign({ subscribed: false }, options));

            wait(20);
            compare(root.calls, 0);
            query.options = options;
            tryCompare(query, "shown", "books");
            query.options = Object.assign({ subscribed: false }, options);
            tryVerify(() => TanStackQuery.client.getQueryCache().find({ queryKey: ["books"] }).getObserversCount() === 0);
        }

        function test_own_client_online_again() {
            const client = new QueryCore.QueryClient();

            QueryCore.onlineManager.setOnline(false);
            const query = createTemporaryObject(queries, root, { client: client, options: { queryKey: ["books"], queryFn: root.read } });

            tryCompare(query, "isPaused", true);
            QueryCore.onlineManager.setOnline(true);
            tryCompare(query, "shown", "books");
        }

        function test_not_a_number_is_equal_to_itself() {
            const query = createTemporaryObject(switchers, root, { options: { queryKey: ["a"], initialData: NaN, enabled: false } });

            changes.target = query;
            changes.clear();
            TanStackQuery.client.setQueryData(["a"], NaN);
            tryVerify(() => query.dataUpdatedAt === query.observer.getCurrentResult().dataUpdatedAt);
            compare(changes.count, 0);
            changes.target = null;
        }

        // TanStack's own tests of this replace `then` with `=`, which this engine does not allow.
        function test_hydrates_a_promise_with_its_result() {
            const promise = Promise.resolve();

            Object.defineProperty(promise, "then", { value: run => { if (run) run("ready"); return promise; } });
            QueryCore.hydrate(TanStackQuery.client, { mutations: [], queries: [{
                queryKey: ["a"], queryHash: "[\"a\"]", dehydratedAt: 1, promise: promise,
                state: { status: "pending", fetchStatus: "fetching", dataUpdatedAt: 0, data: undefined, dataUpdateCount: 0, error: null, errorUpdateCount: 0, errorUpdatedAt: 0, fetchFailureCount: 0, fetchFailureReason: null, fetchMeta: null, isInvalidated: false }
            }] });
            compare(TanStackQuery.client.getQueryData(["a"]), "ready");
        }

        function test_first_request_by_hand_with_a_promise() {
            const options = { queryKey: ["by hand"], queryFn: () => "Emma", experimental_prefetchInRender: true };
            const query = ask(Object.assign({ enabled: false }, options));
            const answers = [];

            query.promise.then(value => answers.push(value));
            query.refetch({ throwOnError: true }).then(result => answers.push(result.status), error => answers.push(String(error)));
            tryCompare(answers, "length", 2);
            compare(answers.sort(), ["Emma", "success"]);

            const peer = ask(Object.assign({}, options, { queryKey: ["peer"], enabled: false }));
            const other = ask(Object.assign({}, options, { queryKey: ["peer"] }));

            tryCompare(other, "data", "Emma");
            tryCompare(peer, "data", "Emma");
        }

        function test_event_of_a_canceled_request() {
            const seen = [];
            const query = ask({
                queryKey: ["canceled"],
                queryFn: ({ signal }) => new Promise((resolve, reject) => {
                    signal.addEventListener("abort", event => {
                        seen.push(event.target.reason.name);
                        reject(event.target.reason);
                    });
                    signal.addEventListener("abort", () => seen.push("cleanup"));
                })
            });

            query.client.cancelQueries({ queryKey: ["canceled"] });
            compare(seen, ["AbortError", "cleanup"]);
        }

        function test_provider_sets_the_client() {
            const client = new QueryCore.QueryClient({ defaultOptions: { queries: { staleTime: 60000 } } });

            createTemporaryObject(providers, root, { client: client });
            verify(TanStackQuery.client === client);
            const query = ask({ queryKey: ["books"], queryFn: root.read });

            tryCompare(query, "isSuccess", true);
            verify(!query.isStale);
        }

        function test_new_client_while_a_query_is_open() {
            const query = ask({ queryKey: ["books"], queryFn: root.read });

            tryCompare(query, "isSuccess", true);
            const old = TanStackQuery.client;

            TanStackQuery.client = new QueryCore.QueryClient();
            tryVerify(() => query.isSuccess && query.data.call === 2);
            compare(old.getQueryCache().find({ queryKey: ["books"] }).getObserversCount(), 0);
        }

        function test_refetch_when_the_app_is_visible_again() {
            const query = ask({ queryKey: ["books"], queryFn: root.read });

            tryCompare(query, "isSuccess", true);
            QueryCore.focusManager.setFocused(false);
            QueryCore.focusManager.setFocused(true);
            tryVerify(() => query.data.call === 2);
        }

        function test_offline() {
            QueryCore.onlineManager.setOnline(false);
            const query = ask({ queryKey: ["books"], queryFn: root.read });

            tryCompare(query, "isPaused", true);
            QueryCore.onlineManager.setOnline(true);
            tryCompare(query, "isSuccess", true);
        }

        function test_client_changes_reach_the_query() {
            const query = ask({ queryKey: ["books"], queryFn: root.read });

            tryCompare(query, "isSuccess", true);
            TanStackQuery.client.setQueryData(["books"], { name: "new" });
            tryCompare(query, "shown", "new");
            TanStackQuery.client.invalidateQueries({ queryKey: ["books"] });
            tryCompare(query, "shown", "books");
        }

        function test_pages() {
            const query = createTemporaryObject(pages, root, { options: {
                queryKey: ["pages"],
                queryFn: ({ pageParam }) => Promise.resolve({ page: pageParam, next: pageParam < 2 ? pageParam + 1 : null }),
                initialPageParam: 1,
                getNextPageParam: last => last.next
            } });

            tryCompare(query, "isSuccess", true);
            verify(query.hasNextPage);
            query.fetchNextPage();
            tryVerify(() => query.data.pages.length === 2);
            compare(query.data.pageParams[1], 2);
            tryCompare(query, "hasNextPage", false);
        }

        function test_mutation() {
            const seen = [];
            const mutation = createTemporaryObject(mutations, root, { options: {
                mutationFn: name => name === "bad" ? Promise.reject(new Error("refused")) : Promise.resolve(name + " saved"),
                onSuccess: data => { seen.push(data); },
                onError: error => { seen.push(error.message); }
            } });

            verify(mutation.isIdle);
            mutation.mutate("Emma");
            tryCompare(mutation, "data", "Emma saved");
            compare(mutation.variables, "Emma");
            mutation.mutate("bad");
            tryCompare(mutation, "isError", true);
            compare(mutation.error.message, "refused");
            compare(mutation.data, undefined);
            mutation.reset();
            tryCompare(mutation, "isIdle", true);
            mutation.mutateAsync("bad").catch(error => { seen.push("caught " + error.message); });
            tryCompare(seen, "length", 4);
            compare(seen, ["Emma saved", "refused", "refused", "caught refused"]);
        }

        function test_restores_saved_queries() {
            const query = ask({ queryKey: ["books"], queryFn: root.read, staleTime: 60000 });

            tryCompare(query, "isSuccess", true);
            const text = JSON.stringify(QueryCore.dehydrate(TanStackQuery.client));
            const next = new QueryCore.QueryClient();

            QueryCore.hydrate(next, JSON.parse(text));
            TanStackQuery.client = next;
            tryVerify(() => query.observer.getCurrentQuery() === next.getQueryCache().find({ queryKey: ["books"] }));
            compare(query.shown, "books");
            compare(root.calls, 1);
        }

        // An update of TanStack Query can add a field to its result. Then this test fails.
        function test_each_field_has_a_property_data() {
            return [
                { tag: "Query", type: queries, observer: QueryCore.QueryObserver, options: { queryKey: ["a"], enabled: false } },
                { tag: "InfiniteQuery", type: pages, observer: QueryCore.InfiniteQueryObserver, options: { queryKey: ["b"], enabled: false } },
                { tag: "Mutation", type: mutations, observer: QueryCore.MutationObserver, options: {} }
            ];
        }

        function test_each_field_has_a_property(row) {
            const object = createTemporaryObject(row.type, root, { options: row.options });
            const result = new row.observer(TanStackQuery.client, row.options).getCurrentResult();

            for (const name in result) {
                verify(name in object, name);
                if (typeof result[name] !== "function" && name !== "promise") compare(object[name], result[name], name);
            }
        }

        function test_over_http() {
            const loader = createTemporaryObject(loaders, root, { source: Server.address + "/tests/remote/App.qml" });

            tryCompare(loader, "status", Loader.Ready);
            tryCompare(loader.item.query, "data", "over HTTP");
        }
    }

    SignalSpy { id: changes; signalName: "dataChanged" }
}

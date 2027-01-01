import QtQuick 2.15
import QtTest 1.15
import "../tanstack-query"
import "../tanstack-query/query-core.mjs" as QueryCore

// An app changes a key and removes the page that uses it in one handler. The functions of a TestCase cannot show this, because `wait` removes objects later than the event loop of an app does. So this happens before the test starts.
Item {
    id: root

    property int step: 0
    property var one: shelves.createObject(root, { objectName: "one" })
    property var two: shelves.createObject(root, { objectName: "two" })
    property var saved: []
    property var answers: []
    property var late: forms.createObject(root)
    property var middle: forms.createObject(root, { book: 10 })
    property var promised: null
    property var finish: null
    property var inTheMiddle: null

    function save(value, context) {
        saved.push(context.mutationKey[0] + " " + value);
        if (context.mutationKey[0] === 10) inTheMiddle = context.client;

        return value;
    }

    // Opens a page, and `run` uses it. An object with `leave` removes the page.
    function open(component, run) {
        const loader = loaders.createObject(root, { sourceComponent: component });

        loader.item.leave = () => { loader.active = false; };
        run(loader.item);
    }

    function saveAll(key, mutation) {
        for (const value of ["one", "two", "three"]) {
            mutation.mutateAsync(value).then(answer => root.answers.push(key + " " + answer), error => root.answers.push(key + " " + error));
        }
    }

    Component { id: loaders; Loader {} }

    Component {
        id: leavesWhilePending

        Mutation {
            property var leave

            options: ({ mutationKey: ["pending"], mutationFn: root.save })
            onIsPendingChanged: if (isPending) leave()
        }
    }

    Component {
        id: leavesAfterSuccess

        Mutation {
            property var leave

            options: ({ mutationKey: ["success"], mutationFn: root.save })
            onIsSuccessChanged: if (isSuccess) leave()
        }
    }

    Component {
        id: leavesWithData

        Query {
            property var leave

            options: ({ queryKey: ["leaves with data"], queryFn: () => "Emma" })
            onIsSuccessChanged: if (isSuccess) leave()
        }
    }

    Component {
        id: shelves

        Item {
            id: shelf

            property int book: 1
            property var requests: []
            property var query: page.createObject(shelf)

            function removePages() {
                book++;
                loader.active = false;
                query.destroy();
            }

            Component {
                id: page

                Query {
                    options: ({
                        queryKey: ["book", shelf.objectName, shelf.book],
                        queryFn: context => {
                            shelf.requests.push(context.queryKey[2]);

                            return context.queryKey[2];
                        }
                    })
                }
            }

            Loader { id: loader; sourceComponent: page }
        }
    }

    Component {
        id: forms

        Item {
            id: form

            property int book: 1

            function saveAndLeave() {
                const answer = value => root.answers.push(value);

                book = 2;
                pages.item.mutate("one");
                pages.item.mutateAsync("two").then(answer, answer);
                pages.item.mutate("three");
                pages.active = false;
            }

            // The library calls the app in the middle of the change to the new client.
            function leaveInTheMiddle() {
                const client = new QueryCore.QueryClient({ defaultOptions: { mutations: { meta: { isNew: true } } } });
                const stop = client.getMutationCache().subscribe(event => {
                    if (event.type !== "observerOptionsUpdated") return;
                    stop();
                    pages.active = false;
                });

                pages.item.client = client;
                pages.item.mutate("one");
                pages.item.mutate("two");
            }

            // Two calls wait, and the library calls the app again while this component already goes away.
            function leaveBeforeTheLastChange() {
                const middle = new QueryCore.QueryClient();
                const last = new QueryCore.QueryClient();
                const stop = middle.getMutationCache().subscribe(event => {
                    if (event.type !== "observerOptionsUpdated") return;
                    stop();
                    page.client = last;
                    page.options = { mutationKey: [30], mutationFn: root.save };
                });
                const page = pages.item;

                page.client = middle;
                page.options = { mutationKey: [29], mutationFn: root.save };
                page.mutate("one");
                page.mutate("two");
                pages.active = false;
            }

            function saveForAShortTime() {
                pages.item.options = { mutationKey: ["short"], mutationFn: root.save, gcTime: 10 };
                pages.item.mutate("one");
                pages.active = false;
            }

            function saveAndForget() {
                const mutation = pages.sourceComponent.createObject(null);

                mutation.options = { mutationKey: [20], mutationFn: root.save };
                mutation.mutate("one");
            }

            Loader {
                id: pages

                sourceComponent: Mutation { options: ({ mutationKey: [form.book], mutationFn: root.save }) }
            }
        }
    }

    Component {
        id: promises

        Query { options: ({ queryKey: ["promise"], experimental_prefetchInRender: true, queryFn: () => new Promise(resolve => { root.finish = resolve; }) }) }
    }

    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            root.step++;
            if (root.step === 2) root.finish("Emma");
            if (root.step !== 1) return;
            root.late.saveAndLeave();
            root.middle.leaveInTheMiddle();
            root.middle.saveAndForget();
            forms.createObject(root).leaveBeforeTheLastChange();
            forms.createObject(root).saveForAShortTime();
            root.open(leavesWhilePending, page => page.mutateAsync("alone").then(answer => root.answers.push("alone " + answer), error => root.answers.push("alone " + error)));
            root.open(leavesWhilePending, page => {
                page.options = { mutationKey: ["queued"], mutationFn: root.save };
                root.saveAll("queued", page);
            });
            root.open(leavesWhilePending, page => {
                const stop = TanStackQuery.client.getMutationCache().subscribe(event => {
                    if (event.type !== "added" || event.mutation.options.mutationKey[0] !== "added") return;
                    stop();
                    page.leave();
                });

                page.options = { mutationKey: ["added"], mutationFn: root.save };
                root.saveAll("added", page);
            });
            root.open(leavesAfterSuccess, page => page.mutate("one"));
            root.open(leavesWithData, () => {});
            gc();
            const query = promises.createObject(root);
            query.promise.then(value => { root.promised = value; });
            query.destroy();
            root.one.removePages();
            root.two.book = 10;
            // This runs after the query heard of the first change, and before it uses that change.
            Qt.callLater(root.two.removePages);
        }
    }

    TestCase {
        name: "Leave"
        when: root.step === 4

        function test_no_request_after_one_change() { compare(root.one.requests, [1]); }

        function test_no_request_after_two_changes() { compare(root.two.requests, [1]); }

        function test_saves_of_a_page_that_goes_away() {
            compare(root.saved.filter(text => text.startsWith("2 ")), ["2 one", "2 two", "2 three"]);
            tryVerify(() => root.answers.includes("two"));
            compare(root.answers.filter(text => text === "two").length, 1);
        }

        function test_saves_of_a_page_that_goes_away_in_the_middle_of_a_change() {
            compare(root.saved.filter(text => text.startsWith("10 ")), ["10 one", "10 two"]);
            verify(root.inTheMiddle.getDefaultOptions().mutations.meta.isNew);
        }

        function test_saves_use_the_last_client_and_options() {
            compare(root.saved.filter(text => /^(29|30) /.test(text)), ["30 one", "30 two"]);
        }

        function test_a_handler_that_removes_the_page_keeps_the_saves() {
            compare(root.saved.filter(text => text === "pending alone").length, 1);
            tryVerify(() => root.answers.includes("alone alone"));
        }

        function test_a_page_that_goes_away_during_a_save_keeps_the_order_data() {
            return [{ tag: "queued" }, { tag: "added" }];
        }

        function test_a_page_that_goes_away_during_a_save_keeps_the_order(row) {
            const expected = ["one", "two", "three"].map(value => row.tag + " " + value);

            tryVerify(() => root.answers.filter(text => text.startsWith(row.tag + " ")).length === 3);
            compare(root.saved.filter(text => text.startsWith(row.tag + " ")), expected);
            compare(root.answers.filter(text => text.startsWith(row.tag + " ")), expected);
        }

        function test_a_page_that_goes_away_after_success_changes_no_result() {
            const { client } = TanStackQuery;

            tryVerify(() => client.getMutationCache().find({ mutationKey: ["success"] }).state.status === "success");
            compare(client.getQueryState(["leaves with data"]).status, "success");
            compare(client.getQueryData(["leaves with data"]), "Emma");
        }

        function test_the_cache_forgets_a_save_of_a_page_that_went_away() {
            verify(root.saved.includes("short one"));
            tryVerify(() => TanStackQuery.client.getMutationCache().find({ mutationKey: ["short"] }) === undefined);
        }

        function test_save_of_a_component_that_nobody_holds() {
            compare(root.saved.filter(text => text.startsWith("20 ")), ["20 one"]);
        }

        function test_promise_of_a_page_that_goes_away() { tryCompare(root, "promised", "Emma"); }
    }
}

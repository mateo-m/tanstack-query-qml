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

    function save(value, context) {
        saved.push(context.mutationKey[0] + " " + value);

        return value;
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
                const client = new QueryCore.QueryClient();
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
                    pages.item.client = last;
                    pages.item.options = { mutationKey: [30], mutationFn: root.save };
                });

                pages.item.client = middle;
                pages.item.options = { mutationKey: [29], mutationFn: root.save };
                pages.item.mutate("one");
                pages.item.mutate("two");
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
            tryCompare(root.answers, "length", 1);
            compare(root.answers, ["two"]);
        }

        function test_saves_of_a_page_that_goes_away_in_the_middle_of_a_change() {
            compare(root.saved.filter(text => text.startsWith("10 ")), ["10 one", "10 two"]);
        }

        function test_saves_use_the_last_client_and_options() {
            compare(root.saved.filter(text => /^(29|30) /.test(text)), ["30 one", "30 two"]);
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

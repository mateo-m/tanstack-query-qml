import QtQuick 2.15
import QtTest 1.15
import "../tanstack-query"
import "../tanstack-query/query-core.mjs" as QueryCore

// Nothing in this file reads the client of the app, so the library must start without it.
TestCase {
    id: root

    property int calls: 0

    name: "Start"

    function test_own_client() { tryCompare(query, "data", 1); }

    // The first signal must not look like a return from the background.
    function test_visible_app_does_not_load_again() {
        tryCompare(query, "isSuccess", true);
        Qt.application.stateChanged(Qt.application.state);
        wait(20);
        compare(root.calls, 1);
    }

    Query {
        id: query

        client: new QueryCore.QueryClient()
        options: ({ queryKey: ["a"], queryFn: () => ++root.calls })
    }
}

import QtQuick 2.15
import QtTest 1.15
import "../tanstack-query"
import "../tanstack-query/query-core.mjs" as QueryCore

// Nothing in this file reads the client of the app, so the library must start without it.
TestCase {
    id: root

    property int calls: 0

    name: "Start"

    // In Qt 5.15, a required property of any object in a delegate takes `index` and the values of the model away.
    function test_delegates_keep_the_model() {
        for (const list of [queries, lists, mutations, rows]) tryVerify(() => list.itemAt(0) && list.itemAt(0).label === "0 Emma");
    }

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

    Repeater {
        id: queries

        model: ["Emma"]
        delegate: Item {
            property string label: index + " " + modelData

            Query { client: query.client; options: ({ queryKey: [modelData], enabled: false }) }
        }
    }

    Repeater {
        id: lists

        model: ["Emma"]
        delegate: Item {
            property string label: index + " " + modelData

            InfiniteQuery { client: query.client; options: ({ queryKey: [modelData, "pages"], enabled: false, initialPageParam: 1, getNextPageParam: () => 2 }) }
        }
    }

    Repeater {
        id: mutations

        model: ["Emma"]
        delegate: Item {
            property string label: index + " " + modelData

            Mutation { client: query.client; options: ({ mutationKey: [modelData] }) }
        }
    }

    Repeater {
        id: rows

        model: ListModel { ListElement { title: "Emma" } }
        delegate: Item {
            property string label: index + " " + (book.data || "")

            Query { id: book; client: query.client; options: ({ queryKey: ["title", title], queryFn: () => title }) }
        }
    }
}

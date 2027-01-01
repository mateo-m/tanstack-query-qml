import QtQuick 2.15
import "query-core.mjs" as QueryCore

Query {
    id: infiniteQuery

    property bool hasNextPage: false
    property bool hasPreviousPage: false
    property bool isFetchNextPageError: false
    property bool isFetchPreviousPageError: false
    property bool isFetchingNextPage: false
    property bool isFetchingPreviousPage: false

    function fetchNextPage(options) { return internals.getAdapter().call("fetchNextPage", [options]); }

    function fetchPreviousPage(options) { return internals.getAdapter().call("fetchPreviousPage", [options]); }

    internals: Internals {
        owner: infiniteQuery
        observerType: QueryCore.InfiniteQueryObserver
    }
}

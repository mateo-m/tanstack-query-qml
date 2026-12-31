import QtQuick 2.15
import "query-core.mjs" as QueryCore

Query {
    property bool hasNextPage: false
    property bool hasPreviousPage: false
    property bool isFetchNextPageError: false
    property bool isFetchPreviousPageError: false
    property bool isFetchingNextPage: false
    property bool isFetchingPreviousPage: false

    function fetchNextPage(options) { return internals.call(function (observer) { return observer.fetchNextPage(options); }); }

    function fetchPreviousPage(options) { return internals.call(function (observer) { return observer.fetchPreviousPage(options); }); }

    createObserver: function (client, options) { return new QueryCore.InfiniteQueryObserver(client, options); }
}

import QtQuick 2.15
import "query-core.mjs" as QueryCore

Query {
    property var fetchNextPage
    property var fetchPreviousPage
    property bool hasNextPage: false
    property bool hasPreviousPage: false
    property bool isFetchNextPageError: false
    property bool isFetchPreviousPageError: false
    property bool isFetchingNextPage: false
    property bool isFetchingPreviousPage: false

    createObserver: function (client, options) { return new QueryCore.InfiniteQueryObserver(client, options); }
}

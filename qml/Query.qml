import QtQuick 2.15
import "query-core.mjs" as QueryCore

Observer {
    property var data
    property real dataUpdatedAt: 0
    property var error: null
    property int errorUpdateCount: 0
    property real errorUpdatedAt: 0
    property int failureCount: 0
    property var failureReason: null
    property string fetchStatus: "idle"
    property bool isEnabled: true
    property bool isError: false
    property bool isFetched: false
    property bool isFetchedAfterMount: false
    property bool isFetching: false
    property bool isInitialLoading: false
    property bool isLoading: false
    property bool isLoadingError: false
    property bool isPaused: false
    property bool isPending: true
    property bool isPlaceholderData: false
    property bool isRefetchError: false
    property bool isRefetching: false
    property bool isStale: true
    property bool isSuccess: false
    property var promise
    property string status: "pending"

    function refetch(options) { return internals.call(function (observer) { return observer.refetch(options); }); }

    createObserver: function (client, options) { return new QueryCore.QueryObserver(client, options); }
}

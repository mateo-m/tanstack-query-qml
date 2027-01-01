import QtQuick 2.15
import "query-core.mjs" as QueryCore

Observer {
    property var context
    property var data
    property var error: null
    property int failureCount: 0
    property var failureReason: null
    property bool isError: false
    property bool isIdle: true
    property bool isPaused: false
    property bool isPending: false
    property bool isSuccess: false
    property string status: "idle"
    property real submittedAt: 0
    property var variables

    function mutate(variables, options) { internals.getAdapter().mutate([variables, options]); }

    function mutateAsync(variables, options) { return internals.getAdapter().call("mutate", [variables, options]); }

    function reset() { internals.getAdapter().call("reset", []); }

    observerType: QueryCore.MutationObserver
}

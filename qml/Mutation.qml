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

    // As in the adapters of TanStack Query, only `mutateAsync` gives the error to its caller.
    function mutate(variables, options) { mutateAsync(variables, options).catch(QueryCore.noop); }

    function mutateAsync(variables, options) {
        return internals.call(function (observer) {
            var answer = observer.mutate(variables, options);

            // This component is gone. The cache keeps a mutation as long as it has an observer.
            if (!observer.hasListeners()) observer.reset();

            return answer;
        });
    }

    function reset() { internals.call(function (observer) { observer.reset(); }); }

    createObserver: function (client, options) { return new QueryCore.MutationObserver(client, options); }
}

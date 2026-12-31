import QtQuick 2.15
import QtTest 1.15
import "../tanstack-query"

// An app changes a key and removes the page that uses it in one handler. The functions of a TestCase cannot show this, because `wait` removes objects later than the event loop of an app does. So this happens before the test starts.
Item {
    id: root

    property int book: 1
    property int step: 0
    property var requests: []

    Component {
        id: page

        Query {
            options: ({
                queryKey: ["book", root.book],
                queryFn: context => {
                    root.requests.push(context.queryKey[1]);

                    return context.queryKey[1];
                }
            })
        }
    }

    Loader { id: loader; sourceComponent: page }

    Timer {
        property var query: page.createObject(root)

        interval: 50
        repeat: true
        running: true
        onTriggered: {
            root.step++;
            if (root.step !== 1) return;
            root.book = 2;
            loader.active = false;
            query.destroy();
        }
    }

    TestCase {
        name: "Leave"
        when: root.step === 4

        function test_no_request_for_an_object_that_goes_away() { compare(root.requests, [1]); }
    }
}

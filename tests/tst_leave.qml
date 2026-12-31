import QtQuick 2.15
import QtTest 1.15
import "../tanstack-query"

// An app changes a key and removes the page that uses it in one handler. The functions of a TestCase cannot show this, because `wait` removes objects later than the event loop of an app does. So this happens before the test starts.
Item {
    id: root

    property int step: 0
    property var one: shelves.createObject(root, { objectName: "one" })
    property var two: shelves.createObject(root, { objectName: "two" })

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

    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            root.step++;
            if (root.step !== 1) return;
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
    }
}

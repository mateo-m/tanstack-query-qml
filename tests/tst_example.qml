import QtQuick 2.15
import QtTest 1.15
import "../example" as Example
import "../example/tanstack-query"
import "../example/tanstack-query/query-core.mjs" as QueryCore
import "server.js" as Server

Item {
    id: root

    readonly property string emma: Server.address + "/title/Emma"
    readonly property string anne: Server.address + "/title/Anne"

    Component { id: pages; Example.Books {} }

    TestCase {
        name: "Example"

        function init() {
            wait(0);
            TanStackQuery.client = new QueryCore.QueryClient();
        }

        function open(address) { return createTemporaryObject(pages, root, { address: address }); }

        function loadAgain(address) {
            let isDone = false;

            TanStackQuery.client.refetchQueries({ queryKey: ["books", address] }).then(() => isDone = true);
            tryVerify(() => isDone);
        }

        function test_example() {
            const page = open(Server.address + "/books.json");

            compare(page.shownText, "Loading…");
            tryCompare(page, "shownText", "Emma\nPersuasion");
            page.address = Server.address + "/none.json";
            tryCompare(page, "shownText", "The server answered 404.", 20000);
        }

        function test_an_old_address_loads_its_own_list() {
            const page = open(root.emma);

            tryCompare(page, "shownText", "Emma");
            page.address = root.anne;
            tryCompare(page, "shownText", "Anne");
            loadAgain(root.emma);
            page.address = root.emma;
            tryCompare(page, "shownText", "Emma");
        }

        function test_a_list_loads_again_after_its_last_page_is_gone() {
            const page = open(root.emma);

            tryCompare(page, "shownText", "Emma");
            const last = pages.createObject(root, { address: root.emma });

            compare(last.shownText, "Emma");
            last.destroy();
            tryVerify(() => TanStackQuery.client.getQueryCache().find({ queryKey: ["books", root.emma] }).getObserversCount() === 1);
            gc();
            loadAgain(root.emma);
            compare(page.shownText, "Emma");
        }
    }
}

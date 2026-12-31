# tanstack-query-qml

**An unofficial port of [TanStack Query](https://tanstack.com/query) to QML.** [Tanner Linsley](https://github.com/tannerlinsley) and the [TanStack Query contributors](https://github.com/TanStack/query/graphs/contributors) made the library. This repository only makes it run in QML. For the web, use the original.

Server data in QtQuick apps: caching, retries, refetching and shared requests, on Qt 5.15 and Qt 6.

- **The real TanStack Query.** The code is `@tanstack/query-core` 5.101.4 without a change, compiled for the JavaScript engine of QML.
- **The same options and results.** What you know from `useQuery` works here, with the same names.
- **Tested with TanStack's own tests.** 496 of its 507 tests pass in Qt 5.15 and in Qt 6. The other 11 [need something that QML does not have](https://github.com/mateo-m/tanstack-query-qml/wiki/Differences).
- **Only one folder.** Copy it into your app. There is nothing to compile.

## Usage

Download `tanstack-query-qml-0.1.0.zip` from the [releases](https://github.com/mateo-m/tanstack-query-qml/releases), and put its `tanstack-query` folder in your app.

```qml
import QtQuick 2.15
import "tanstack-query"
import "request.js" as Request

Text {
    text: books.isPending ? "Loading…"
        : books.isError ? books.error.message
        : books.data.length + " books"

    Query {
        id: books

        options: ({
            queryKey: ["books", "https://example.org/books.json"],
            queryFn: Request.requestBooks
        })
    }
}
```

Put the address of your own server there. [Getting started](https://github.com/mateo-m/tanstack-query-qml/wiki/Getting-started) has `request.js`.

## Documentation

<!-- code: none -->

The [wiki](https://github.com/mateo-m/tanstack-query-qml/wiki) has what is special to QML: [getting started](https://github.com/mateo-m/tanstack-query-qml/wiki/Getting-started), [the components](https://github.com/mateo-m/tanstack-query-qml/wiki/Components), [the differences](https://github.com/mateo-m/tanstack-query-qml/wiki/Differences), and [development](https://github.com/mateo-m/tanstack-query-qml/wiki/Development). For everything else, read the [documentation of TanStack Query](https://tanstack.com/query/latest/docs/framework/react/overview).

## Credits

<!-- code: none -->

All the credit for the library goes to [Tanner Linsley](https://github.com/tannerlinsley), [Dominik Dorfmeister](https://github.com/TkDodo) and the other contributors of [TanStack Query](https://github.com/TanStack/query). If this port is useful to you, star the original. TanStack did not make this port and does not endorse it.

## License

[MIT](LICENSE), like TanStack Query.

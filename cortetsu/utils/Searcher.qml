import "scripts/fzf.js" as Fzf
import "scripts/fuzzysort.js" as Fuzzy
import QtQuick
import Quickshell

// Base for the launcher's searchable catalogues. Two engines: fzf over one
// field (`key`, or `selector`), or fuzzysort over several weighted fields.
// Subclasses may rewrite the query in transformSearch (e.g. drop a prefix).
Singleton {
    id: searcher

    required property list<QtObject> list
    property string key: "name"
    property bool useFuzzy: false
    property var extraOpts: ({})
    property list<string> keys: [key]
    property list<real> weights: [1]

    readonly property var _fzfIndex: useFuzzy ? null
        : new Fzf.Finder(list, Object.assign({ selector: item => searcher.selector(item) }, extraOpts))
    readonly property list<var> _fuzzyIndex: useFuzzy ? list.map(item => {
        const entry = { _item: item };
        keys.forEach(field => entry[field] = Fuzzy.prepare(item[field]));
        return entry;
    }) : []

    function transformSearch(search: string): string {
        return search;
    }

    function selector(item: var): string {
        return item[key];
    }

    function _weighted(result: var): real {
        let total = 0;
        for (let i = 0; i < weights.length; i++)
            total += result[i].score * weights[i];
        return total;
    }

    function _byScoreThenLength(a: var, b: var): int {
        if (a.score !== b.score)
            return b.score - a.score;
        return selector(a.item).trim().length - selector(b.item).trim().length;
    }

    function query(search: string): var {
        const text = transformSearch(search.trim().replace(/\s+/g, " "));
        if (text === "")
            return list.slice();
        if (useFuzzy) {
            const opts = Object.assign({ all: true, keys: keys, scoreFn: r => _weighted(r) }, extraOpts);
            return Fuzzy.go(text, _fuzzyIndex, opts).map(r => r.obj._item);
        }
        return _fzfIndex.find(text).sort(_byScoreThenLength).map(r => r.item);
    }
}

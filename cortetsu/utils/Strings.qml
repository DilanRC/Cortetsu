pragma Singleton

import Quickshell

// Matches an id against a user list of patterns. An entry written as
// ^…$ is a regular expression; anything else must equal the id exactly.
Singleton {
    property var _compiled: ({})

    function _pattern(entry: string): var {
        if (entry.length < 2 || entry[0] !== "^" || entry[entry.length - 1] !== "$")
            return null;
        if (!(entry in _compiled))
            _compiled[entry] = new RegExp(entry);
        return _compiled[entry];
    }

    function testRegexList(filterList: list<string>, target: string): bool {
        return filterList.some(entry => {
            const re = _pattern(entry);
            return re ? re.test(target) : entry === target;
        });
    }
}

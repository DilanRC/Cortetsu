import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import {test} from 'node:test';

const path = new URL('../../cortetsu/modules/CortetsuNotificationModel.js', import.meta.url);
const model = vm.createContext({});
if (fs.existsSync(path))
    vm.runInContext(fs.readFileSync(path, 'utf8').replace(/^\.pragma library\s*/, ''), model);
const plain = value => JSON.parse(JSON.stringify(value));
const entry = id => ({id, summary: id});

const limits = {total: 0, app: 0};

test('a save carries only what changed, split by what the file already holds', () => {
    const {request, sent} = plain(model.patchRequest([entry('c'), entry('a')], new Set(['b']), new Set(['a', 'b']), 3,
        {total: 300, app: 30}));
    assert.deepEqual(request, {added: [entry('c')], changed: [entry('a')], removed: ['b'],
        clear_revision: 3, limit: 300, app_limit: 30});
    assert.equal(sent, 2);
    assert.equal(model.patchRequest([], [], new Set(), -1, limits), null);
});

test('a burst past one frame stays for the next save, and an oversized entry never blocks it', () => {
    const big = id => ({id, body: 'x'.repeat(300 * 1024)});
    const first = model.patchRequest([big('c'), big('b'), big('a')], [], new Set(), 0, limits);
    assert.deepEqual(plain(first.request.added.map(item => item.id)), ['a'], 'the oldest first: the owner prepends the rest');
    assert.equal(first.sent, 1);
    const some = plain(model.patchRequest([entry('c'), entry('b'), entry('a')], [], new Set(), 0, limits));
    assert.deepEqual(some.request.added.map(item => item.id), ['c', 'b', 'a'], 'one save keeps newest first');
    // The owner measures UTF-8 bytes: 400000 characters of three are 1.2 MB.
    for (const [text, bytes] of [['a', 1], ['ñ', 2], ['語', 3], ['😀', 4]])
        assert.equal(model.utf8Length(text), bytes, text);
    const wide = plain(model.patchRequest([entry('b'), {id: 'w', body: '語'.repeat(400000)}], [], new Set(), 0, limits));
    assert.deepEqual([wide.request.added, wide.sent], [[entry('b')], 2]);
    const huge = model.patchRequest([{id: 'h', body: 'x'.repeat(600 * 1024)}, entry('a')], [], new Set(), 0, limits);
    assert.deepEqual(plain(huge.request.added), [entry('a')]);
    assert.equal(huge.sent, 2);
});

test('only a complete owner answer confirms a save', () => {
    const digest = '58e0494c51d30eb3494f7c9198986bb9';
    const answer = {base: '', digest, count: 1, removed: ['a']};
    assert.deepEqual(plain(model.parsePatch(JSON.stringify(answer))), answer);
    for (const broken of [{base: 'x'}, {digest: ''}, {count: -1}, {removed: [1]}, {removed: null}])
        assert.equal(model.parsePatch(JSON.stringify({...answer, ...broken})), null, JSON.stringify(broken));
    assert.equal(model.parsePatch(''), null);
});

test('a prior clear does not erase a new notification when the old array is reread', () => {
    assert.equal(typeof model.externalEdit, 'function');
    const result = model.externalEdit([], []);
    assert.deepEqual(plain(result), {removed: [], savedIds: []});
    assert.deepEqual(['after-clear'].filter(id => !result.removed.includes(id)), ['after-clear']);
    assert.deepEqual(plain(model.externalEdit(['a', 'b'], [entry('b')])), {removed: ['a'], savedIds: ['b']});
});

test('malformed history and readback are failures instead of empty successful saves', () => {
    assert.equal(typeof model.parseHistory, 'function');
    for (const text of ['', '{}', 'null', '[{"summary":"no id"}]', '[{"id":"a"},{"id":"a"}]', '[{"id":{}}]'])
        assert.equal(model.parseHistory(text), null, text);
    assert.deepEqual(plain(model.parseHistory('[{"id":7,"summary":"legacy"}]')), [{id: '7', summary: 'legacy'}]);
    assert.equal(model.externalEdit([], null), null);
    assert.equal(model.externalEdit([], [{id: false}]), null);
    assert.equal(model.parseHistory(JSON.stringify(Array(2049).fill(entry('x')))), null);
});

test('DND accepts only confirmed booleans and exact optional revisions', () => {
    assert.equal(typeof model.parseDnd, 'function');
    assert.deepEqual(plain(model.parseDnd('{"dnd":true}')), {dnd: true});
    assert.deepEqual(plain(model.parseDnd('{"dnd":false,"revision":8}')), {dnd: false, revision: 8});
    for (const text of ['', '{}', '[]', '{"dnd":"false"}', '{"dnd":1}', '{"dnd":true,"revision":1.5}', '{"dnd":false,"revision":9007199254740992}'])
        assert.equal(model.parseDnd(text), null, text);
});

test('clear revisions identify explicit clears without replaying an old clear after restart', () => {
    assert.equal(typeof model.observeClear, 'function');
    const baseline = {revision: 7, pending: false};
    assert.deepEqual(plain(model.observeClear(null, baseline)), {clear: false, moved: false, state: baseline});
    const pending = {revision: 8, pending: true};
    assert.deepEqual(plain(model.observeClear(baseline, pending)), {clear: true, moved: true, state: pending});
    const complete = {revision: 8, pending: false};
    assert.deepEqual(plain(model.observeClear(pending, complete)), {clear: false, moved: true, state: complete});
    assert.deepEqual(plain(model.observeClear(complete, complete)), {clear: false, moved: false, state: complete});
    assert.equal(model.observeClear(complete, baseline), null);
    for (const invalid of [{revision: -1}, {revision: 0.5}, {revision: 9007199254740992}, {revision: 8, pending: 'false'}])
        assert.equal(model.observeClear(baseline, invalid), null);
});

test('popup timeout: -1 means the server default, 0 never expires, positive values are kept', () => {
    assert.equal(typeof model.popupTimeout, 'function');
    // notify-send and most clients send -1 ("let the server decide").
    assert.equal(model.popupTimeout(-1, 5000), 5000);
    assert.equal(model.popupTimeout(-1, 7000), 7000);
    assert.equal(model.popupTimeout(0, 5000), 0);
    assert.equal(model.popupTimeout(1200, 5000), 1200);
    // A broken preference must not turn every default popup into a resident one.
    assert.equal(model.popupTimeout(-1, -3), 5000);
    assert.equal(model.popupTimeout(-1, undefined), 5000);
    assert.equal(model.popupTimeout(undefined, 4000), 4000);
    // "Expire automatically" off: -1 never expires, explicit timeouts still apply.
    assert.equal(model.popupTimeout(-1, 5000, false), 0);
    assert.equal(model.popupTimeout(1200, 5000, false), 1200);
    assert.equal(model.popupTimeout(-1, 5000, true), 5000);
});

test('a fullscreen window shortens or hides a popup on its own screen only', () => {
    const times = (...args) => plain(model.popupTimeouts(...args));
    assert.deepEqual(times(-1, 5000, true, 2000, false), {expire: 5000, fullscreen: 2000});
    assert.deepEqual(times(-1, 5000, true, 2000, true), {expire: 2000, fullscreen: 0});
    assert.deepEqual(times(7000, 5000, true, 2000, false), {expire: 7000, fullscreen: 0});
    assert.deepEqual(times(0, 5000, true, 2000, false), {expire: 0, fullscreen: 0});
    assert.deepEqual(times(-1, 5000, false, 2000, false), {expire: 0, fullscreen: 0});
    assert.deepEqual(times(-1, 1000, true, 2000, false), {expire: 1000, fullscreen: 0});
    const done = {id: 1, fullscreenDone: true}, live = {id: 2, fullscreenDone: false};
    assert.deepEqual(plain(model.popupsOn([done, live], false, true)), [done, live]);
    assert.deepEqual(plain(model.popupsOn([done, live], true, false)), [live]);
    assert.deepEqual(plain(model.popupsOn([done, live], true, true)), []);
});

test('popup timeout over fullscreen: the fullscreen default replaces only the server default', () => {
    assert.equal(model.popupTimeout(-1, 5000, true, 2000), 2000);
    assert.equal(model.popupTimeout(-1, 5000, true, undefined), 5000);
    assert.equal(model.popupTimeout(-1, 5000, true, -1), 5000);
    assert.equal(model.popupTimeout(7000, 5000, true, 2000), 7000);
    assert.equal(model.popupTimeout(0, 5000, true, 2000), 0);
    assert.equal(model.popupTimeout(-1, 5000, false, 2000), 0);
});

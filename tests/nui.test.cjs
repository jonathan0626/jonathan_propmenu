const test = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { runInNewContext } = require('node:vm');

const asset = file => readFileSync(join(__dirname, '../html', file), 'utf8');
const html = asset('index.html');
const script = asset('script.js');
const settle = () => new Promise(resolve => setImmediate(resolve));

function target() {
    const events = {};
    return {
        addEventListener(name, fn) { events[name] = fn; },
        emit(name, data = {}) {
            events[name]({ preventDefault() {}, target: this, ...data });
        }
    };
}

function fixture(reply = () => ({ status: 'ok' })) {
    const nodes = {};
    const requests = [];
    const window = target();
    let now = 0;
    let tick;
    for (const [attrs, id] of html.matchAll(/<[^>]*?\bid="([^"]+)"[^>]*>/g)) {
        nodes[id] = {
            ...target(), value: '', textContent: '', disabled: false,
            hidden: /\bhidden\b/.test(attrs), focus() {}, blur() {}, style: {}
        };
    }
    runInNewContext(script, {
        window, document: { getElementById: id => nodes[id] },
        GetParentResourceName: () => 'renamed_props',
        async fetch(url, options) {
            requests.push({ url, method: options.method, body: JSON.parse(options.body) });
            return { ok: true, json: async () => reply() };
        },
        Date: { now: () => now },
        setInterval(callback) { tick = callback; return 1; },
        clearInterval() { tick = null; }
    });
    return {
        nodes, requests,
        show: (session, propId) => window.emit('message', { data: { action: 'show', session, propId } }),
        preview: (session, remainingMs, cameraEpoch = 1) => window.emit('message', { data: {
            action: 'showPreviewPanel', session, cameraEpoch, propId: 'lamp_1', durationMs: 15000, remainingMs
        }}),
        hide: session => window.emit('message', { data: { action: 'hidePreviewPanel', session } }),
        submit(value) { nodes.propId.value = value; nodes.form.emit('submit'); },
        key(name, key, repeat = false) {
            window.emit(name, { key, repeat, code: key === 'Escape' ? key : 'Key' + key.toUpperCase() });
        },
        blur: () => window.emit('blur'),
        advance(ms) { now += ms; tick?.(); },
        calls: name => requests.filter(r => r.url === 'https://renamed_props/' + name).map(r => r.body)
    };
}

test('a fresh document asks for its session and resumes the original countdown', async () => {
    const ui = fixture();
    assert.deepEqual(ui.calls('ready'), [{ session: null }]);
    ui.show(7);
    ui.preview(7, 6000);
    assert.equal(ui.nodes.timer.textContent, '6 s');
    assert.equal(ui.nodes.progress.style.width, '40%');
    ui.advance(3000);
    assert.equal(ui.nodes.timer.textContent, '3 s');
    ui.key('keydown', 'Escape');
    await settle();
    assert.deepEqual(ui.calls('cancelPreview'), [{ session: 7 }]);
});

test('a restored model name is editable and duplicate startup messages keep the draft', () => {
    const ui = fixture();
    ui.show(10, 'chair');
    assert.equal(ui.nodes.propId.value, 'chair');
    ui.nodes.propId.value = 'table';
    ui.show(10);
    assert.equal(ui.nodes.propId.value, 'table');
    ui.submit(ui.nodes.propId.value);
    assert.deepEqual(ui.calls('previewProp'), [{ session: 10, propId: 'table' }]);
});

test('only valid model names are posted to the current resource', async () => {
    const ui = fixture(() => ({ status: 'error', message: 'Try another model' }));
    ui.show(1);
    for (const invalid of ['', '   ', 'two words', 'bad/name', 'x'.repeat(101)]) {
        ui.submit(invalid);
        await settle();
        assert.ok(ui.nodes.error.textContent);
    }
    assert.equal(ui.calls('previewProp').length, 0);
    const prefix = 'Lamp_1-test.';
    for (const valid of ['a', prefix.padEnd(100, 'x')]) {
        ui.submit(valid);
        await settle();
        assert.equal(ui.requests.at(-1).method, 'POST');
        assert.deepEqual(ui.calls('previewProp').at(-1), { session: 1, propId: valid });
        assert.equal(ui.nodes.error.textContent, 'Try another model');
        assert.equal(ui.nodes.menu.hidden, false);
        assert.equal(ui.nodes.submit.disabled, false);
    }
});

test('failed callbacks leave the form available to retry', async () => {
    const ui = fixture(() => { throw new Error('Unavailable'); });
    ui.show(1);
    ui.submit('lamp_1');
    await settle();
    assert.equal(ui.nodes.error.hidden, false);
    assert.equal(ui.nodes.propId.value, 'lamp_1');
    assert.equal(ui.nodes.propId.readOnly, false);
    ui.submit('lamp_1');
    assert.equal(ui.calls('previewProp').length, 2);
    await settle();
});

test('double submission and late failures cannot disturb a new session', async () => {
    let release;
    const pending = new Promise(resolve => { release = resolve; });
    const ui = fixture(() => pending);
    ui.show(1);
    ui.submit('lamp_1');
    ui.submit('lamp_1');
    assert.deepEqual(ui.calls('previewProp'), [{ session: 1, propId: 'lamp_1' }]);
    ui.show(2);
    ui.nodes.propId.value = 'next';
    release({ status: 'error', message: 'Stale' });
    await settle();
    assert.equal(ui.nodes.menu.hidden, false);
    assert.equal(ui.nodes.propId.value, 'next');
    assert.equal(ui.nodes.submit.disabled, false);
    assert.doesNotMatch(ui.nodes.error.textContent, /Stale/);
});

test('preview controls target the active session and stale messages stay hidden', async () => {
    const ui = fixture();
    ui.show(2);
    ui.preview(1);
    assert.equal(ui.nodes.preview.hidden, true);
    ui.submit('lamp_1');
    await settle();
    assert.equal(ui.nodes.preview.hidden, true);
    ui.preview(2);
    ui.hide(1);
    assert.equal(ui.nodes.preview.hidden, false);
    assert.equal(ui.nodes.menu.hidden, true);
    assert.equal(ui.nodes.model.textContent, 'lamp_1');
    assert.equal(ui.nodes.timer.textContent, '15 s');
    ui.advance(7500);
    assert.equal(ui.nodes.timer.textContent, '8 s');
    assert.equal(ui.nodes.progress.style.width, '50%');
    ui.nodes.rotate.emit('click');
    await settle();
    assert.deepEqual(ui.calls('rotateProp'), [{ session: 2 }]);
    ui.nodes.close.emit('click');
    await settle();
    assert.deepEqual(ui.calls('cancelPreview'), [{ session: 2 }]);
    ui.hide(2);
    assert.ok(ui.nodes.menu.hidden && ui.nodes.preview.hidden);
});

test('a failed rotation can be retried without resetting the preview', async () => {
    let status = 'error';
    const ui = fixture(() => ({ status }));
    ui.show(8);
    ui.preview(8);
    ui.nodes.rotate.emit('click');
    ui.nodes.rotate.emit('click');
    await settle();
    assert.equal(ui.calls('rotateProp').length, 1);
    assert.equal(ui.nodes['control-error'].hidden, false);
    assert.equal(ui.nodes.rotate.disabled, false);
    status = 'ok';
    ui.nodes.rotate.emit('click');
    await settle();
    assert.equal(ui.nodes['control-error'].hidden, true);
    assert.equal(ui.nodes.preview.hidden, false);
});

test('cancel and Escape each request one cancellation', async () => {
    const ui = fixture();
    ui.show(3);
    ui.nodes.cancel.emit('click');
    await settle();
    ui.show(4);
    ui.preview(4);
    ui.key('keydown', 'Escape');
    ui.key('keydown', 'Escape', true);
    await settle();
    assert.deepEqual(ui.calls('cancelPreview'), [{ session: 3 }, { session: 4 }]);
});

test('camera keys are scoped to preview and released on keyup or focus loss', async () => {
    const ui = fixture();
    ui.show(5);
    ui.key('keydown', 'w');
    assert.deepEqual(ui.calls('cameraKeys'), []);
    ui.preview(5);
    ui.key('keydown', 'W');
    ui.key('keydown', 'w', true);
    ui.key('keydown', 'a');
    ui.key('keyup', 'w');
    ui.blur();
    for (const key of 'sdqe') ui.key('keydown', key);
    ui.blur();
    await settle();
    const states = ['w', 'wa', 'a', '', 's', 'sd', 'sdq', 'sdqe', ''];
    assert.deepEqual(ui.calls('cameraKeys'), states.map((keys, i) => ({
        session: 5, cameraEpoch: 1, sequence: i + 1, keys: [...keys]
    })));
});

test('a restored camera starts a new key stream and ignores delayed panels', () => {
    const ui = fixture();
    ui.show(8);
    ui.preview(8);
    ui.key('keydown', 'a');
    ui.preview(8, 4000, 2);
    ui.preview(8, 10000, 1);
    ui.key('keydown', 'w');
    assert.equal(ui.nodes.timer.textContent, '4 s');
    assert.deepEqual(ui.calls('cameraKeys').at(-1), {
        session: 8, cameraEpoch: 2, sequence: 1, keys: ['w']
    });
});

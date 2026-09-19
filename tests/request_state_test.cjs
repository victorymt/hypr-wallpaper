const test = require('node:test');
const assert = require('node:assert/strict');
const { create } = require('./load-qml-library.cjs')('RequestState.js');

function fixture() {
  let now = 0;
  const starts = [], sends = [], stops = [], kills = [], callbackErrors = [];
  const client = create({
    now: () => now, changed() {}, start: epoch => starts.push(epoch),
    send: (epoch, request) => sends.push({ epoch, request }),
    stop: epoch => stops.push(epoch), kill: epoch => kills.push(epoch),
    callbackError: error => callbackErrors.push(error),
  });
  return { client, starts, sends, stops, kills, callbackErrors,
    advance(ms) { now += ms; client.tick(); },
    ready() { client.receive(client.epoch, '{"ready":true}'); },
    reply(id, result, epoch = client.epoch) { client.receive(epoch, JSON.stringify({ id, ...result })); },
  };
}

test('startup deadline is not extended by subsequent requests', () => {
  const f = fixture(), results = [];
  f.client.request('scan', {}, r => results.push(r));
  f.advance(9000);
  f.client.request('render', {}, r => results.push(r));
  f.advance(1000);
  assert.equal(f.client.state, 'stopping');
  assert.equal(results.length, 2);
  assert.ok(results.every(r => !r.ok && r.fatal));
  assert.equal(f.client.count(), 0);
  assert.equal(f.starts.length, 1);
  f.advance(1999);
  assert.equal(f.kills.length, 0);
  f.advance(1);
  f.advance(5000);
  assert.equal(f.kills.length, 1);
});

test('deadlines start on send; render timeout fails the entire session once', () => {
  const f = fixture(), results = [];
  const scan = f.client.request('scan', {}, r => results.push(r));
  f.advance(9000);
  f.ready();
  const render = f.client.request('render', {}, r => results.push(r));
  f.advance(29999);
  assert.equal(results.length, 0);
  f.advance(1);
  assert.equal(results.length, 2);
  f.reply(render, {ok: true, url: 'late'});
  f.reply(scan, {ok: true, items: []});
  f.client.exited(f.client.epoch);
  assert.equal(results.length, 2);
  assert.equal(f.client.state, 'failed');
});

test('scan has a 120 second deadline', () => {
  const f = fixture(), results = [];
  f.client.request('scan', {}, r => results.push(r)); f.ready();
  f.advance(119999); assert.equal(results.length, 0);
  f.advance(1); assert.match(results[0].error, /图片库超时/);
});

test('out-of-order, duplicate and unknown responses do not steal callbacks', () => {
  const f = fixture(), results = [];
  const a = f.client.request('scan', {}, r => results.push(['a', r.ok]));
  const b = f.client.request('render', {}, r => results.push(['b', r.ok]));
  f.ready();
  f.reply(b, {ok: true, url: 'file:///b'});
  f.reply(b, {ok: true, url: 'file:///duplicate'});
  f.reply(999, {ok: true, url: 'unknown'});
  f.reply(a, {ok: true, items: []});
  assert.deepEqual(results, [['b', true], ['a', true]]);
  assert.equal(f.client.count(), 0);
});

test('an image error is local and callback exceptions cannot leak pending requests', () => {
  const f = fixture();
  const a = f.client.request('render', {}, () => { throw Error('consumer'); });
  const b = f.client.request('scan', {}, () => {});
  f.ready(); f.reply(a, {ok: false, error: 'corrupt image'});
  assert.equal(f.client.state, 'ready');
  assert.equal(f.callbackErrors.length, 1);
  f.reply(b, {ok: true, items: []});
  assert.equal(f.client.count(), 0);
});

for (const response of ['bad json', '[]', '{}', '{"id":1,"ok":true}', '{"id":1,"ok":false}', '{"id":1,"ok":true,"items":[null]}']) {
  test(`invalid protocol releases requests: ${response}`, () => {
    const f = fixture(), results = [];
    f.client.request('scan', {}, r => results.push(r)); f.ready();
    f.client.receive(f.client.epoch, response);
    assert.equal(f.client.state, 'stopping');
    assert.equal(results.length, 1);
    assert.equal(f.client.count(), 0);
  });
}

test('fault callbacks cannot restart automatically; manual recovery waits for exit', () => {
  const f = fixture(), rejected = [], recovered = [];
  f.client.request('scan', {}, () => f.client.request('render', {}, r => rejected.push(r)));
  f.ready(); const oldEpoch = f.client.epoch;
  f.client.fail('failed');
  assert.equal(rejected.length, 1);
  assert.equal(f.starts.length, 1);
  const id = f.client.request('scan', {}, r => recovered.push(r), {recover: true});
  assert.equal(f.starts.length, 1);
  f.client.exited(oldEpoch);
  assert.equal(f.starts.length, 2);
  assert.equal(f.client.state, 'starting');
  f.client.receive(oldEpoch, '{"ready":true}');
  f.reply(id, {ok: true, items: []}, oldEpoch);
  f.client.exited(oldEpoch);
  assert.equal(recovered.length, 0);
  f.ready(); f.reply(id, {ok: true, items: []});
  assert.equal(recovered.length, 1);
  assert.equal(f.client.state, 'ready');
});

test('unexpected idle exit requires explicit recovery, including reentrant recovery', () => {
  const f = fixture();
  f.client.request('scan', {}, () => {
    f.client.request('scan', {}, () => {}, {recover: true});
  });
  f.ready(); f.client.exited(f.client.epoch);
  assert.equal(f.client.state, 'starting');
  assert.equal(f.starts.length, 2);
  assert.equal(f.stops.length, 0);
  assert.equal(f.client.count(), 1);
});

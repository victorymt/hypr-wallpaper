const test = require('node:test');
const assert = require('node:assert/strict');
const { create } = require('./load-qml-library.cjs')('RenderQueue.js');
const item = id => ({key: String(id), path: `/library/${id}.png`, error: ''});
const entry = (id, priority = id) => ({item: item(id), priority});
const finish = (q, job) => q.complete(job, {ok: true, url: `file:///${job.key}`});

test('queue is bounded, preview has priority, and at most two jobs execute', () => {
  const q = create();
  q.updateThumbnails(Array.from({length: 1000}, (_, i) => entry(i)));
  q.request(item(9999), 'preview');
  assert.equal(q.queued.length, 65);
  assert.equal(q.take().kind, 'preview');
  assert.equal(q.take().key, '0:thumb');
  assert.equal(q.take(), null);
  assert.equal(q.activeCount(), 2);
});

test('viewport replaces queued work and duplicate copies use nearest priority', () => {
  const q = create();
  q.updateThumbnails([entry(1), entry(2), entry(3)]);
  const active = q.take();
  q.updateThumbnails([entry(4, 100), entry(5, 10), entry(4, 1)]);
  assert.equal(q.queued.length, 2);
  assert.equal(q.take().key, '4:thumb');
  finish(q, active);
  assert.equal(q.take().key, '5:thumb');
});

test('rapid selection keeps latest pending preview even when latest is cached', () => {
  const q = create();
  q.request(item(1), 'preview'); finish(q, q.take());
  q.updateThumbnails([entry(10), entry(11)]); q.take(); q.take();
  q.request(item(2), 'preview'); q.request(item(3), 'preview');
  assert.equal(q.queued.filter(j => j.kind === 'preview').length, 1);
  assert.equal(q.queued[0].key, '3:preview');
  q.request(item(1), 'preview');
  assert.equal(q.queued.filter(j => j.kind === 'preview').length, 0);
});

test('generation reset retains in-flight identity and ignores stale/duplicate completion', () => {
  const q = create();
  q.request(item(1), 'preview'); const old = q.take();
  q.reset(); q.request(item(1), 'preview');
  assert.equal(q.take(), null);
  finish(q, old);
  assert.equal(q.rendered['1:preview'], undefined);
  const current = q.take();
  finish(q, old);
  assert.equal(q.activeCount(), 1);
  finish(q, current);
  assert.equal(q.activeCount(), 0);
  assert.equal(q.rendered['1:preview'], 'file:///1:preview');
});

test('fault pauses dispatch, releases slots and recovery rebuilds fresh demand', () => {
  const q = create();
  q.updateThumbnails([entry(1), entry(2), entry(3)]);
  const a = q.take(), b = q.take();
  q.pause(); q.updateThumbnails([entry(4)]);
  assert.equal(q.take(), null);
  q.complete(a, {ok: false, error: 'backend stopped'});
  q.complete(b, {ok: false, error: 'backend stopped'});
  assert.equal(q.activeCount(), 0);
  assert.equal(q.queued.length, 0);
  q.reset(); q.resume();
  assert.equal(q.take(), null);
  q.updateThumbnails([entry(5)]);
  assert.equal(q.take().key, '5:thumb');
});

test('bad source is skipped and retry clears only the requested error', () => {
  const q = create();
  q.request({...item(0), error: 'corrupt'}, 'preview');
  assert.equal(q.take(), null);
  q.request(item(1), 'preview');
  q.complete(q.take(), {ok: false, error: 'decode failure'});
  q.request(item(1), 'preview');
  assert.equal(q.take(), null);
  q.request(item(1), 'preview', true);
  assert.equal(q.take().key, '1:preview');
});

for (const [label, selection] of [
  ['broken image', {...item(2), error: 'corrupt'}],
  ['same-key broken image', {...item(1), error: 'corrupt'}],
  ['empty selection', null],
]) {
  test(`${label} removes pending preview without disturbing active thumbnails`, () => {
    const q = create();
    q.updateThumbnails([entry(10), entry(11), entry(12)]);
    const first = q.take(), second = q.take();
    const generation = q.generation;
    q.request(item(1), 'preview');
    q.request(selection, 'preview');

    assert.equal(Object.values(q.demands).some(demand => demand.kind === 'preview'), false);
    assert.equal(q.queued.some(job => job.kind === 'preview'), false);
    assert.equal(q.activeCount(), 2);
    assert.equal(q.generation, generation);

    // Rebuilding for a new viewport or completion must not resurrect the preview.
    q.updateThumbnails([entry(12), entry(13)]);
    finish(q, first);
    const third = q.take();
    assert.equal(third.key, '12:thumb');
    finish(q, second);
    const fourth = q.take();
    assert.equal(fourth.key, '13:thumb');
    finish(q, third);
    finish(q, fourth);
    assert.equal(q.activeCount(), 0);
    assert.equal(q.take(), null);
  });
}

test('active preview completes normally after clearing; next valid preview is prioritized and deduplicated', () => {
  const q = create();
  q.request(item(1), 'preview');
  const active = q.take();
  q.request(item(2), 'preview');
  q.request({...item(3), error: 'corrupt'}, 'preview');
  assert.equal(q.activeCount(), 1);
  finish(q, active);
  assert.equal(q.activeCount(), 0);
  assert.equal(q.rendered['1:preview'], 'file:///1:preview');
  assert.equal(q.take(), null);

  q.updateThumbnails([entry(10)]);
  q.request(item(4), 'preview');
  q.request(item(4), 'preview');
  const preview = q.take(), thumbnail = q.take();
  assert.equal(preview.key, '4:preview');
  assert.equal(thumbnail.key, '10:thumb');
  assert.equal(q.take(), null);
  finish(q, preview);
  finish(q, thumbnail);
  assert.equal(q.activeCount(), 0);
  assert.equal(q.take(), null);
});

test('invalid thumbnail requests preserve the current preview demand', () => {
  const q = create();
  q.request(item(1), 'preview');
  q.request(null, 'thumb');
  q.request({...item(1), error: 'corrupt'}, 'thumb');
  const preview = q.take();
  assert.equal(preview.key, '1:preview');
  finish(q, preview);
  assert.equal(q.take(), null);
});

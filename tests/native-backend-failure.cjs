const assert = require('node:assert/strict');
const fs = require('node:fs');
const { run, ipc, state, delay, clickControl, key } = require('./native-input.cjs');
const control = process.env.HYPR_WALLPAPER_TEST_CONTROL;
const startsPath = process.env.HYPR_WALLPAPER_TEST_STARTS;
const starts = () => fs.existsSync(startsPath) ? fs.readFileSync(startsPath, 'utf8').trim().split('\n').filter(Boolean).length : 0;
const mode = value => fs.writeFileSync(control, value);
async function until(predicate, description, timeout = 10000) {
  const end = Date.now() + timeout;
  while (Date.now() < end) {
    if (predicate(state())) return;
    await delay(100);
  }
  throw Error(`Timed out: ${description}; ${ipc('status')}`);
}
(async () => {
  assert.ok(control && startsPath, 'Use run-native.cjs --backend-failure');
  assert.ok(state().configPath.startsWith('/tmp/'));
  const wallpaper = run('awww', ['query']);
  for (const failure of ['scan-exit', 'render-exit', 'malformed', 'render-hang']) {
    mode(failure);
    if (!state().shown) ipc('open');
    else await clickControl('refresh');
    if (failure === 'render-hang') {
      await until(s => s.activeRenderCount > 0, 'hung render started');
      // The real 30-second timeout does not need a surface or keyboard focus.
      ipc('close');
    }
    await until(s => s.backendState === 'failed', failure, failure === 'render-hang' ? 35000 : 10000);
    assert.equal(state().libraryLoading, false);
    assert.equal(state().activeRenderCount, 0);
    assert.equal(state().pendingRequestCount, 0);
    assert.equal(state().queuedThumbCount, 0);
    assert.ok(state().backendError);
    assert.ok(state().libraryError);
    const failedStarts = starts();
    await delay(600);
    assert.equal(starts(), failedStarts, 'No automatic restart after failure');
    if (failure !== 'render-hang') {
      await until(s => !!s.ui.controls?.errorDetails, 'error details entry');
      await clickControl('errorDetails');
      await until(s => s.ui.detailsOpen && s.ui.focus === 'closeDetails', 'backend error details');
      assert.ok(state().ui.detailsText.includes(state().libraryError));
      const errors = state().ui.errors.filter(e => e.source === 'library' || e.source === 'preview');
      assert.equal(new Set(errors.map(e => e.message)).size, errors.length, 'duplicate backend errors are merged');
      const selected = state().selectedId;
      key('TAB'); key('RIGHT'); key('RETURN');
      assert.equal(state().selectedId, selected);
      assert.equal(state().busy, false);
    }
    mode('ok');
    if (failure === 'render-hang') ipc('open');
    else await clickControl('retryLibrary');
    await until(s => s.backendState === 'ready' && !s.libraryLoading && !s.libraryError
      && s.selectedId >= 0 && s.previewReadyId === s.selectedId, `recover ${failure}`);
    if (failure !== 'render-hang') await until(s => !s.ui.detailsOpen, 'resolved details close');
    await until(s => s.visibleThumbReadyCount >= Math.min(5, s.visibleThumbCount) && s.visibleThumbCount > 0,
      `thumbnails after ${failure}`);
    assert.equal(starts(), failedStarts + 1, 'Only the explicit retry starts a new backend');
    console.log(`PASS ${failure}: requests released, no auto restart, refresh recovers`);
  }
  assert.equal(run('awww', ['query']), wallpaper);
  ipc('close');
})().catch(error => { console.error(error); process.exitCode = 1; });

// Drive the picker with a deliberately slow sampler and a separate fake apply.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { run, ipc, state, delay, key, focusPreview, clickControl } = require('./native-input.cjs');
const directory = path.dirname(process.env.HYPR_WALLPAPER_CONFIG);
const samples = () => fs.readFileSync(path.join(directory, 'samples.jsonl'), 'utf8').trim().split('\n').map(JSON.parse);
const late = () => fs.readFileSync(path.join(directory, 'late.log'), 'utf8').trim().split('\n');
const first = '#f3a8ba';
const second = '#80dbf7';
async function until(predicate, label) {
  for (let n = 0; n < 100; ++n) {
    const s = state();
    if (predicate(s)) return s;
    await delay(50);
  }
  throw new Error(`Timed out waiting for ${label}: ${JSON.stringify(state())}`);
}
(async () => {
  assert.ok(directory.startsWith('/tmp/hypr-wallpaper-native-'));
  assert.equal(state().configPath, process.env.HYPR_WALLPAPER_CONFIG);
  const before = run('awww', ['query']);
  ipc('open');
  await until(s => s.paletteState === 'ready' && s.palette[0] === first && s.accent === first && s.ui.controls?.paletteStrip, 'first selected image and accent');
  await focusPreview();
  key('RIGHT');
  await until(() => samples().length > 1, 'slow preview started');
  key('RIGHT');
  await until(s => s.selectedId === 2 && s.paletteState === 'ready' && s.palette[0] === second && s.accent === second, 'newer selection');
  assert.deepEqual(late(), ['1']);
  assert.deepEqual(state().palette, [second, '#b6cde4', '#ead9bf', '#142232', '#ebf2f5']);
  key('HOME');
  await until(s => s.selectedId === 0 && s.palette[0] === first, 'cached first image');
  assert.equal(samples().length, 3);
  for (const args of samples()) {
    assert.deepEqual(args.slice(0, -1), ['--dry-run', '-j', 'hex', 'image']);
    assert.equal(path.dirname(args.at(-1)), process.env.HYPR_WALLPAPER_DIR);
  }
  console.log('PASS dry-run isolation, stale response rejection, original path, palette order and cache');
  // Reopening on the same path must discard the exiting sampler's output.
  key('RIGHT');
  await until(() => samples().length === 4, 'second slow preview');
  ipc('close');
  ipc('open');
  await until(s => s.selectedId === 1 && s.paletteState === 'ready' && s.accent === '#ffab99', 'fresh sample after reopen');
  assert.deepEqual(late(), ['1', '1']);
  assert.equal(samples().length, 5);
  await clickControl('refresh');
  await until(s => samples().length === 6 && s.paletteState === 'ready', 'resample after refresh');
  assert.equal(samples().at(-1).at(-1), state().selectedPath);
  console.log('PASS late sampler returned a palette after cancellation, reopen and refresh resampled');
  await focusPreview();
  key('END');
  await until(s => s.selectedId === 15 && s.paletteState === 'unavailable' && s.canApply && s.accent === '#6ee7b7', 'unavailable palette');
  assert.deepEqual(state().palette, []);
  assert.equal(state().applyError, '');
  assert.ok(!fs.existsSync(process.env.HYPR_WALLPAPER_TEST_LOG));
  key('HOME');
  await until(s => s.palette[0] === first, 'palette restored');
  await clickControl('settings');
  await until(s => s.ui.settingsOpen && s.ui.focus === 'closeButton', 'settings ready');
  for (let i = 0; i < 30 && state().ui.focus !== 'mintSwatch'; ++i) { key('TAB'); await delay(80); }
  assert.equal(state().ui.focus, 'mintSwatch');
  key('SPACE');
  await until(s => s.accentName === 'mint' && s.accent === '#6ee7b7', 'fixed accent');
  for (let i = 0; i < 3; ++i) key('TAB');
  await until(s => s.ui.focus === 'wallpaperSwatch' && s.ui.settings.focusVisible, 'keyboard access to automatic accent');
  key('SPACE');
  await until(s => s.accentName === 'wallpaper' && s.accent === first, 'automatic accent');
  key('ESCAPE');
  ipc('close');
  await until(s => !s.mounted && s.paletteState === 'idle' && s.palette.length === 0, 'palette released');
  assert.equal(JSON.parse(fs.readFileSync(process.env.HYPR_WALLPAPER_CONFIG)).accentName, 'wallpaper');
  assert.equal(run('awww', ['query']), before);
  console.log('PASS missing palette leaves Apply enabled, automatic accent persists, real wallpaper unchanged');
})().catch(e => { console.error(e); process.exitCode = 1; });

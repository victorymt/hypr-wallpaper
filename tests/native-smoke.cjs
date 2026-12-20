const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const { focusPreview, clickControl, click, drag, movePointer, holdPointer, geometry } = require('./native-input.cjs');

const root = path.resolve(__dirname, '..');
const config = path.join(root, 'quickshell');
const run = (command, args) => execFileSync(command, args, { encoding: 'utf8', timeout: 10000 }).trim();
const ipc = method => run('quickshell', ['-p', config, 'ipc', 'call', 'wallpaper', method]);
const state = () => JSON.parse(ipc('status'));
const delay = ms => new Promise(resolve => setTimeout(resolve, ms));
const layers = () => Object.values(JSON.parse(run('hyprctl', ['layers', '-j']))).flatMap(monitor => Object.values(monitor.levels).flat()).filter(layer => layer.namespace === 'hypr-wallpaper-ui');
const wallpaper = () => run('awww', ['query']);
let testStarted = false;
async function until(predicate, label) {
  for (let i = 0; i < 200; i++) {
    if (predicate(state())) return;
    await delay(50);
  }
  throw new Error(`Timed out: ${label}; ${ipc('status')}`);
}
function key(key, mods = '') {
  assert.equal(state().shown, true, 'Do not send input without the picker');
  run('hyprctl', ['dispatch', `hl.dsp.send_shortcut({mods=${JSON.stringify(mods)}, key=${JSON.stringify(key)}})`]);
}
function passed(name) { console.log(`PASS ${name}`); }

(async () => {
  const initial = state();
  assert.ok(initial.configPath.startsWith('/tmp/'), 'Run a dedicated instance with HYPR_WALLPAPER_CONFIG under /tmp');
  assert.equal(initial.configPath, process.env.HYPR_WALLPAPER_CONFIG, 'Use node tests/run-native.cjs');
  assert.ok(process.env.HYPR_WALLPAPER_TEST_LOG, 'Use the isolated fake Matugen runner');
  testStarted = true;
  const before = wallpaper();
  ipc('open');
  await until(s => s.previewReadyId === s.selectedId && s.selectedId >= 0, 'initial image');
  await until(s => s.renderedThumbCount >= Math.min(7, s.count), 'visible thumbnails');
  await until(s => s.visibleThumbCount > 0 && s.visibleThumbReadyCount >= Math.min(5, s.visibleThumbCount), 'decoded visible thumbnails');
  assert.ok(state().queuedThumbCount <= 64);
  await focusPreview();
  if (process.argv.includes('--broken-image')) {
    key('END');
    await until(s => s.selectedId === 15 && s.previewError && s.previewReadyId === -1, 'broken image error');
    key('RETURN');
    assert.equal(state().busy, false);
    await until(s => !!s.ui.controls.previewDetails, 'preview details entry');
    await clickControl('previewDetails');
    await until(s => s.ui.detailsOpen && s.ui.focus === 'closeDetails', 'preview details');
    assert.ok(state().ui.detailsText.includes(state().previewError));
    key('ESCAPE');
    await until(s => !s.ui.detailsOpen && s.ui.focus === 'previewDetails', 'preview detail focus restored');
    key('HOME');
    await until(s => s.previewReadyId === 0 && !s.previewError, 'recovery after missing image');
    assert.equal(wallpaper(), before);
    ipc('close');
    passed('broken image disables apply and selecting a valid image recovers');
    return;
  }
  assert.equal(state().count, 16);
  assert.equal(layers().length, 1);
  assert.equal(layers()[0].y, 0);
  passed('one transparent surface with all 16 fixtures');

  await delay(400);
  const g = geometry();
  const visible = state().visibleThumbs;
  const candidate = visible.find(item => item.inViewport && item.x > 0 && item.id !== state().selectedId);
  assert.ok(candidate, 'a visible thumbnail other than the current selection');
  const preferences = JSON.parse(fs.readFileSync(initial.configPath, 'utf8'));
  const thumbnailHeight = g.h < 600 ? 96 : preferences.thumbnailHeight ?? 144;
  const scalePadding = Math.ceil(thumbnailHeight * ((preferences.centerScale ?? 1.22) - 1) / 2);
  const stripWidth = g.w - g.margin * 2 - (g.w < 1200 ? 24 : 32);
  const stripX = g.x + g.margin + (g.w - g.margin * 2 < 650 ? 12 : 16);
  const thumbnailY = g.y + g.h - scalePadding - 12 - thumbnailHeight / 2;
  const hoverTarget = visible.find(item => item.inViewport
    && item.x > 0
    && item.x + item.width < stripWidth
    && item.id !== state().selectedId);
  assert.ok(hoverTarget, 'a safe thumbnail hover target');
  const selectedBeforeHover = state().selectedId;
  const hoverPointer = holdPointer(stripX + hoverTarget.x + hoverTarget.width / 2, thumbnailY, 5000);
  try {
    await until(s => s.ui?.preview?.hoverCandidateId === hoverTarget.id, 'hover candidate');
    await until(s => s.previewing && s.ui?.preview?.hoverPreviewId === hoverTarget.id && !s.ui.controls.apply.enabled, 'hover preview suspends apply');
    assert.equal(state().ui.preview.hoverPreviewKind, 'preview', 'hover uses the full preview cache');
    assert.equal(state().selectedId, selectedBeforeHover, 'hover preview does not change selection');
    key('RETURN');
    await until(s => !s.previewing && s.ui?.preview?.hoverPreviewId === -1 && s.ui.controls.apply.enabled,
      'Return restores the selected preview without applying it');
    assert.equal(state().selectedId, selectedBeforeHover);
    assert.equal(state().busy, false);
    assert.equal(state().completedId, -1);
    passed('hover keeps selection and Return dismisses the temporary preview safely');
  } finally {
    hoverPointer.kill('SIGTERM');
    await delay(100);
    await movePointer(1, 1);
  }
  await until(s => s.ui?.preview?.hoverPreviewId === -1, 'hover preview cleared after leaving');
  const toolbarHover = holdPointer(stripX + hoverTarget.x + hoverTarget.width / 2, thumbnailY, 5000);
  try {
    await until(s => s.ui?.preview?.hoverPreviewId === hoverTarget.id, 'second hover preview');
    const apply = state().ui.controls.apply;
    await movePointer(g.x + apply.x + apply.width / 2, g.y + apply.y + apply.height / 2);
    await until(s => !s.previewing && s.ui.preview.hoverPreviewId === -1 && s.ui.controls.apply.enabled
      && s.previewReadyId === selectedBeforeHover, 'toolbar restores the selected preview');
  } finally {
    toolbarHover.kill('SIGTERM');
    await movePointer(1, 1);
  }
  passed('moving directly from a thumbnail to Apply restores the selected preview');

  await click(g.x + g.margin + (g.w - g.margin * 2 < 650 ? 12 : 16) + candidate.x + candidate.width / 2,
    thumbnailY);
  await until(s => s.selectedId === candidate.id && s.previewReadyId === candidate.id, 'clicked thumbnail preview');
  const clicked = state().visibleThumbs.find(item => item.id === candidate.id && Math.abs(item.x - candidate.x) < 1);
  assert.ok(clicked, 'clicking a thumbnail preserves its viewport position');
  passed('thumbnail click changes selection without moving the strip');

  // Drag the strip and verify the item that lands at the viewport center is
  // also the image selected by Gallery and shown by PreviewPane.
  const dragSource = state().visibleThumbs.find(item => item.inViewport
    && item.x > item.width * 1.5
    && item.x + item.width < stripWidth - item.width * 1.5);
  assert.ok(dragSource, 'a safe thumbnail drag source');
  const sourceX = stripX + dragSource.x + dragSource.width / 2;
  await drag(sourceX, thumbnailY, sourceX - dragSource.width * 1.8, thumbnailY);
  function centeredThumbnail(snapshot) {
    return snapshot.filter(item => item.inViewport).reduce((best, item) => {
      if (!best) return item;
      const center = stripWidth / 2;
      return Math.abs(item.x + item.width / 2 - center)
        < Math.abs(best.x + best.width / 2 - center) ? item : best;
    }, null);
  }
  await until(s => {
    const centered = centeredThumbnail(s.visibleThumbs);
    return centered && s.previewReadyId === s.selectedId && centered.id === s.selectedId;
  }, 'drag settles on the selected center thumbnail');
  passed('drag snapping keeps the center thumbnail and large preview synchronized');
  await focusPreview();

  key('END');
  await until(s => s.previewReadyId === 15 && s.ui.preview.height > s.ui.preview.width
    && centeredThumbnail(s.visibleThumbs)?.id === 15 && s.visibleThumbReadyCount === s.visibleThumbCount,
    'portrait and centered thumbnails');
  const portraitWidth = state().ui.preview.width;
  const landscape = state().visibleThumbs.find(item => item.inViewport && item.id !== 15
    && item.x > 0 && item.x + item.width < stripWidth);
  assert.ok(landscape, 'a visible landscape thumbnail beside the portrait');
  const landscapeHover = holdPointer(stripX + landscape.x + landscape.width / 2, thumbnailY, 5000);
  try {
    await until(s => s.ui?.preview?.hoverPreviewId === landscape.id, 'landscape hover over portrait');
    const hovered = state().ui.preview;
    assert.ok(hovered.width > portraitWidth && hovered.width > hovered.height,
      'landscape preview can use the full area independently of the selected portrait');
  } finally {
    landscapeHover.kill('SIGTERM');
    await movePointer(g.x + g.w / 2, g.y + g.stripY / 2);
  }
  await until(s => !s.previewing && s.ui.preview.width === portraitWidth && s.ui.preview.slots === 1,
    'leaving the rail restores a single portrait slot');
  passed('landscape hover fits independently of selected portrait and releases its slot');
  key('HOME');
  for (let i = 0; i < 8; i++) key('RIGHT');
  await until(s => s.selectedId === 8 && s.previewReadyId === 8, 'rapid preview');
  assert.equal(wallpaper(), before);
  passed('portrait, rapid selection, and preview without wallpaper changes');

  await clickControl('favorite');
  await delay(350);
  assert.ok(JSON.parse(fs.readFileSync(initial.configPath, 'utf8')).favorites.includes(state().selectedPath));
  await clickControl('favorite');
  await delay(350);
  assert.ok(!JSON.parse(fs.readFileSync(initial.configPath, 'utf8')).favorites.includes(state().selectedPath));
  passed('favorite button adds and removes persistent favorites');

  key('f', 'CTRL');
  for (const character of 'lake') key(character);
  await until(s => s.count === 4, 'filtered lake images');
  const searchSelected = state().selectedId;
  key('LEFT');
  key('RETURN');
  assert.equal(state().selectedId, searchSelected);
  assert.equal(state().busy, false);
  key('a', 'CTRL');
  for (const character of 'zzzzzz') key(character);
  await until(s => s.count === 0 && s.selectedId === -1, 'empty results');
  key('a', 'CTRL');
  key('BACKSPACE');
  await until(s => s.count === 16 && s.selectedId >= 0 && s.previewReadyId === s.selectedId, 'search cleared and preview restored');
  passed('search, empty state, and keyboard isolation in the search field');

  key('ESCAPE');
  await until(s => !s.mounted && !s.windowAlive && s.previewReadyId === -1, 'window unloaded');
  assert.equal(layers().length, 0);
  for (let i = 0; i < 5; i++) { ipc('open'); ipc('close'); ipc('open'); }
  await until(s => s.shown && s.windowAlive && s.previewReadyId === s.selectedId, 'reopen after interrupted animation');
  assert.equal(layers().length, 1);
  await focusPreview();
  passed('Escape releases the surface; interrupted open/close leaves one window');

  key('HOME');
  await until(s => s.previewReadyId === 0 && centeredThumbnail(s.visibleThumbs)?.id === 0, 'first image centered');
  key('RETURN');
  assert.equal(state().busy, true);
  key('RIGHT');
  key('RETURN');
  await until(s => !s.busy && s.completedId === 0, 'captured apply selection');
  const applied = JSON.parse(fs.readFileSync(process.env.HYPR_WALLPAPER_TEST_LOG, 'utf8').trim().split('\n')[0]);
  assert.deepEqual(applied, ['image', state().completedPath]);
  await delay(500);
  assert.equal(state().shown, true);
  assert.equal(state().selectedId, 1);
  passed('single apply operation captures its target and preserves continued browsing');

  await until(s => s.previewReadyId === 1, 'second image');
  key('RETURN');
  await until(s => s.completedId === 1 && !s.mounted && !s.windowAlive, 'completion closes picker');
  assert.equal(wallpaper(), before);
  assert.equal(JSON.parse(fs.readFileSync(initial.configPath, 'utf8')).selectedPath, state().selectedPath);
  passed('simulated completion, resource release, and selection persistence');

  ipc('open');
  await until(s => s.shown && s.previewReadyId === 1, 'failure session');
  await focusPreview();
  fs.writeFileSync(process.env.HYPR_WALLPAPER_TEST_EXIT, '7');
  key('RETURN');
  await until(s => !s.busy && s.applyError.includes('7'), 'apply failure surfaced');
  await delay(500);
  assert.equal(state().shown, true, 'Failed apply keeps the picker open');
  fs.writeFileSync(process.env.HYPR_WALLPAPER_TEST_EXIT, '0');
  key('RETURN');
  await until(s => !s.busy && !s.applyError && !s.mounted, 'retry succeeds');
  assert.equal(wallpaper(), before);
  passed('apply failure stays visible and a retry succeeds');

  ipc('open');
  await until(s => s.shown && s.previewReadyId === 1, 'settings session');
  await delay(350);
  await clickControl('settings');
  key('TAB'); key('SPACE');
  key('TAB'); key('RIGHT');
  key('TAB'); key('RIGHT');
  // Spacing -> visible count -> scale -> inertia -> snap -> sensitivity -> duration.
  for (let i = 0; i < 6; i++) key('TAB');
  key('RIGHT');
  // Duration -> infinite -> border -> radius -> width -> mint -> ice.
  for (let i = 0; i < 6; i++) key('TAB');
  key('SPACE');
  await delay(350);
  const appearance = JSON.parse(fs.readFileSync(initial.configPath, 'utf8'));
  assert.equal(appearance.animations, false);
  assert.equal('dim' in appearance, false);
  assert.equal(appearance.thumbnailHeight, 152);
  assert.equal(appearance.thumbnailSpacing, 12);
  assert.equal(appearance.duration, 240);
  assert.equal(appearance.accentName, 'ice');
  // Follow the visible focus through all remaining swatches before resetting.
  for (let n = 0; n < 6 && state().ui.focus !== 'reset'; ++n) {
    const previous = state().ui.focus;
    key('TAB');
    await until(s => s.ui.focus !== previous, 'advance swatch focus');
  }
  assert.equal(state().ui.focus, 'reset');
  key('SPACE');
  await until(s => s.accentName === 'mint', 'default accent restored');
  key('TAB');
  await until(s => s.ui.focus === 'closeButton', 'focus wraps to close');
  key('SPACE');
  await until(s => s.shown && !s.ui.settingsOpen, 'settings dismissed');
  key('ESCAPE');
  await until(s => !s.mounted, 'settings session closed');
  const reset = JSON.parse(fs.readFileSync(initial.configPath, 'utf8'));
  assert.equal(reset.animations, true);
  assert.equal('dim' in reset, false);
  assert.equal(reset.accentName, 'mint');
  passed('settings keyboard cycle, controls, persistence, and reset');
  console.log('Native smoke checks passed. Real wallpaper is unchanged.');
})().catch(error => {
  console.error(error);
  try { if (testStarted) ipc('close'); } catch { }
  process.exitCode = 1;
});

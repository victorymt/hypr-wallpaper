// Native regressions for rendered settings, focus visibility and error recovery.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const { run, ipc, state, delay, key, click, focusPreview } = require('./native-input.cjs');
const directory = path.dirname(process.env.HYPR_WALLPAPER_CONFIG);
const shot = name => run('grim', [path.join(directory, `${name}.png`)]);
async function until(predicate, label) {
  for (let i = 0; i < 150; ++i) {
    if (predicate(state())) return;
    await delay(80);
  }
  throw new Error(`Timed out: ${label}`);
}
async function clickNamed(name) {
  await until(s => s.ui.controls?.[name]?.enabled, name);
  const r = state().ui.controls[name];
  await click(r.x + r.width / 2, r.y + r.height / 2);
  await delay(100);
}
async function focusNamed(name, backwards = false) {
  for (let i = 0; i < 30; ++i) {
    if (state().ui.focus === name) return;
    key('TAB', backwards ? 'SHIFT' : '');
    await delay(100);
    if (state().ui.settingsOpen) assert.equal(state().ui.settings.focusVisible, true, `focus visible: ${state().ui.focus}`);
  }
  throw new Error(`Cannot focus ${name}; focus=${state().ui.focus}`);
}
async function openDetails() {
  await clickNamed('errorDetails');
  await until(s => s.ui.detailsOpen && s.ui.focus === 'closeDetails', 'details focused');
}

(async () => {
  assert.ok(directory.startsWith('/tmp/hypr-wallpaper-native-'));
  const before = run('awww', ['query']);
  ipc('open');
  await until(s => s.previewReadyId === s.selectedId && s.selectedId >= 0 && s.ui.preview, 'preview');
  if (process.argv.includes('--ui-read-error')) {
    await until(s => s.ui.errors.some(e => e.source === 'settings' && e.stage === 'read'), 'settings read failure');
    await openDetails();
    assert.ok(state().ui.detailsText.includes(state().configPath));
    assert.equal(state().ui.controls.retrySave, undefined, 'read failures cannot overwrite the config via retry');
    assert.ok(fs.statSync(state().configPath).isDirectory());
    shot('settings-read-error');
    key('ESCAPE');
    console.log('PASS settings read diagnostics without a save recovery action');
    return;
  }
  if (!process.argv.includes('--ui-save-error')) {
    if (!process.argv.includes('--ui-details')) {
      await clickNamed('settings');
      await until(s => s.ui.settingsOpen && s.ui.focus === 'closeButton', 'settings');
      const visited = new Set();
      for (let i = 0; i < 19; ++i) {
        key('TAB');
        await delay(100);
        const ui = state().ui;
        visited.add(ui.focus);
        assert.equal(ui.settings.focusVisible, true, `visible setting ${ui.focus}`);
        if (ui.focus === 'closeButton') break;
      }
      assert.ok(visited.has('radiusSlider') && visited.has('borderWidthSlider') && visited.has('reset'));
      await focusNamed('reset', true);
      assert.ok(state().ui.settings.contentY > 0);
      const close = state().ui.controls.closeButton;
      shot('settings-bottom');
      await focusNamed('animations', true);
      assert.equal(state().ui.controls.closeButton.y, close.y, 'header does not scroll');
      key('SPACE'); // Disable animations for deterministic style checks.
      await focusNamed('radiusSlider');
      for (let i = 0; i < 16; ++i) key('LEFT');
      await until(s => s.ui.preview.radius === 0, 'square preview');
      shot('preview-radius-0');
      for (let i = 0; i < 8; ++i) key('RIGHT');
      await until(s => s.ui.preview.radius === 16, 'radius 16');
      for (let i = 0; i < 8; ++i) key('RIGHT');
      await until(s => s.ui.preview.radius === 32, 'radius 32');
      await focusNamed('borderWidthSlider');
      for (let i = 0; i < 4; ++i) key('LEFT');
      await until(s => s.ui.preview.borderWidth === 0, 'zero width');
      key('RIGHT');
      await until(s => s.ui.preview.borderWidth === 1, 'width 1');
      for (let i = 0; i < 3; ++i) key('RIGHT');
      await until(s => s.ui.preview.borderWidth === 4, 'width 4');
      await focusNamed('borderSwitch', true);
      key('SPACE');
      await until(s => s.ui.preview.borderWidth === 0 && !s.ui.controls.borderWidthSlider.enabled, 'border off');
      assert.equal(state().ui.preview.radius, 32, 'radius is independent of border');
      key('TAB'); key('TAB');
      await until(s => s.ui.focus === 'mintSwatch', 'disabled slider skipped');
      await focusNamed('borderSwitch', true);
      key('SPACE');
      await until(s => s.ui.preview.borderWidth === 4, 'width restored');
      key('ESCAPE');
      await until(s => !s.ui.settingsOpen && s.ui.focus === 'settings', 'settings focus restored');
      shot('preview-radius-32-border-4');
      ipc('close');
      await until(s => !s.mounted, 'close');
      ipc('open');
      await until(s => s.ui.preview?.radius === 32 && s.ui.preview?.borderWidth === 4, 'persisted appearance');
      await focusPreview();
      key('END');
      await until(s => s.selectedId === 15 && s.previewReadyId === 15, 'portrait');
      assert.ok(state().ui.preview.height > state().ui.preview.width);
      shot('portrait-styled');
      key('HOME');
      for (let i = 0; i < 8; ++i) key('RIGHT');
      await until(s => s.selectedId === 8 && s.previewReadyId === 8 && s.ui.preview.slots === 1, 'rapid switch cleanup');
      console.log('PASS preview border/radius rendering, persistence, portrait and settings focus visibility');

      // A new file proves F5 performs a real scan, including from the search field.
      const extra = path.join(process.env.HYPR_WALLPAPER_DIR, 'new-ui-fixture.webp');
      fs.copyFileSync(state().selectedPath, extra);
      key('f', 'CTRL');
      key('F5');
      await until(s => s.count === 17 && s.previewReadyId === s.selectedId, 'F5 refresh');
      await focusNamed('refresh');
      assert.equal(state().ui.focus, 'refresh');
      await focusPreview();
      console.log('PASS keyboard refresh and search focus isolation');
    }

    await focusPreview();
    fs.writeFileSync(process.env.HYPR_WALLPAPER_TEST_EXIT, '7');
    key('RETURN');
    await until(s => !s.busy && s.ui.errors.some(e => e.source === 'apply'), 'apply failure');
    await openDetails();
    assert.ok(state().ui.detailsText.includes('UI diagnostic'));
    assert.ok(state().ui.detailsText.length > 2000);
    const selection = state().selectedId;
    key('TAB');
    key('RIGHT'); key('RETURN');
    assert.equal(state().selectedId, selection);
    assert.equal(state().busy, false);
    await focusNamed('copyDetails');
    const types = spawnSync('wl-paste', ['--list-types'], {encoding: 'utf8', timeout: 5000}).stdout?.trim().split('\n') ?? [];
    const sensitive = types.some(type => /concealed|password|sensitive/i.test(type));
    const mime = types.find(type => type.startsWith('image/'))
      || types.find(type => type.startsWith('text/plain')) || types[0];
    const previous = mime ? spawnSync('wl-paste', ['--no-newline', '--type', mime], {timeout: 5000}) : null;
    try {
      key('SPACE');
      await until(s => s.ui.copied, 'copy details');
      assert.equal(run('wl-paste', ['--no-newline']), state().ui.detailsText);
    } finally {
      // wl-copy forks a selection owner. Do not leave its stdout/stderr pipes
      // attached to spawnSync, which would wait until the clipboard changes.
      if (previous?.status === 0) spawnSync('wl-copy', [...(sensitive ? ['--sensitive'] : []), '--type', mime],
        {input: previous.stdout, stdio: ['pipe', 'ignore', 'ignore'], timeout: 5000});
      else spawnSync('wl-copy', ['--clear'], {stdio: 'ignore', timeout: 5000});
    }
    shot('apply-error-details');
    // Clipboard restoration may temporarily move Wayland keyboard focus.
    const textArea = state().ui.controls.errorText;
    // Its full document can be taller than the clipped ScrollView viewport.
    await click(textArea.x + 16, textArea.y + 16);
    await until(s => s.ui.focus === 'errorText', 'error text focused');
    key('END', 'CTRL');
    await until(s => s.ui.detailsScroll.contentY > 0, 'long diagnostic scrolls to the end');
    shot('apply-error-details-end');
    await focusNamed('copyDetails');
    key('TAB');
    await until(s => s.ui.focus === 'closeDetails', 'details focus cycle');
    key('ESCAPE');
    await until(s => !s.ui.detailsOpen && s.ui.focus === 'errorDetails', 'detail origin restored');
    fs.writeFileSync(process.env.HYPR_WALLPAPER_TEST_EXIT, '0');
    await focusPreview();
    key('RETURN');
    await until(s => !s.mounted && !s.applyError, 'manual apply retry');
    console.log('PASS complete diagnostics, scrolling, clipboard, details focus cycle and manual apply recovery');
    if (process.argv.includes('--ui-details')) return;

  }
  ipc('open');
  await until(s => s.previewReadyId === s.selectedId && s.ui.preview, 'reopen');
  await delay(400);
  const configPath = state().configPath;
  const backup = configPath + '.backup';
  for (const recreate of [false, true]) {
    fs.renameSync(configPath, backup);
    fs.mkdirSync(configPath);
    try {
      await clickNamed('settings');
      await focusNamed('animations');
      key('SPACE');
      await until(s => s.ui.errors.some(e => e.source === 'settings' && e.stage === 'write'), 'save failure');
      key('ESCAPE');
      await until(s => !s.ui.settingsOpen && s.ui.focus === 'settings', 'close settings after save failure');
      await openDetails();
      assert.ok(state().ui.detailsText.includes(configPath));
      shot('settings-save-error');
      await clickNamed('retrySave');
      await delay(300);
      assert.ok(state().saveError, 'retry before fixing the path stays failed');
      fs.rmdirSync(configPath);
      if (!recreate) fs.renameSync(backup, configPath);
      await clickNamed('retrySave');
      await until(s => !s.saveError && !s.ui.detailsOpen, 'save retry');
      assert.ok(fs.statSync(configPath).isFile());
      if (recreate) fs.unlinkSync(backup);
    } finally {
      if (fs.existsSync(backup)) {
        if (fs.existsSync(configPath)) {
          if (fs.statSync(configPath).isDirectory()) fs.rmdirSync(configPath);
          else fs.unlinkSync(configPath);
        }
        fs.renameSync(backup, configPath);
      }
    }
  }
  await clickNamed('settings');
  await focusNamed('reset');
  key('SPACE');
  await until(s => s.ui.preview.radius === 16 && s.ui.preview.borderWidth === 1, 'reset appearance');
  key('ESCAPE');
  assert.equal(run('awww', ['query']), before);
  console.log('PASS settings write diagnostics, manual save recovery and defaults');
})().catch(error => {
  try {
    fs.writeFileSync(path.join(directory, 'failure-state.json'), JSON.stringify(state(), null, 2));
    shot('failure');
  } catch (_) {}
  console.error(error);
  process.exitCode = 1;
}).finally(() => { ipc('close'); });

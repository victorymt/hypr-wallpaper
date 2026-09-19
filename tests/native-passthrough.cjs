const assert = require('node:assert/strict');
const path = require('node:path');
const { run, ipc, state, delay, dispatch, key, click, geometry, focusPreview, clickControl } = require('./native-input.cjs');
const config = path.join(__dirname, 'input-probe');
const probeState = () => JSON.parse(run('quickshell', ['-p', config, 'ipc', 'call', 'probe', 'status']));
const probeWindow = () => JSON.parse(run('hyprctl', ['clients', '-j'])).find(client => client.title === 'Wallpaper input probe');
const pointer = JSON.parse(run('hyprctl', ['cursorpos', '-j']));
let testStarted = false;
let probeStarted = false;

(async () => {
  assert.ok(state().configPath.startsWith('/tmp/'), 'Use an isolated test instance');
  testStarted = true;
  ipc('open');
  await focusPreview();
  run('quickshell', ['-p', config, '--no-duplicate', '--daemonize']);
  probeStarted = true;
  await delay(900);
  const probe = probeWindow();
  assert.ok(probe, 'Probe must be mapped');
  // Use a side gap, away from the preview, settings and top-corner notifications.
  const g = geometry();
  const previewWidth = Math.min(g.w >= 1700 ? 1120 : 980, g.w - (g.w < 650 ? 32 : 120));
  const settingsLeft = g.x + g.w - Math.min(294, g.w - 32) - (g.w < 650 ? 16 : 28);
  const gaps = [[g.x, g.x + (g.w - previewWidth) / 2],
    [g.x + (g.w + previewWidth) / 2, settingsLeft]]
    .map(([left, right]) => [Math.max(left + 12, probe.at[0] + 12), Math.min(right - 12, probe.at[0] + probe.size[0] - 12)])
    .filter(([left, right]) => right > left).sort((a, b) => (b[1] - b[0]) - (a[1] - a[0]));
  assert.ok(gaps.length, 'Probe needs visible space beside the preview and settings');
  const top = Math.max(probe.at[1] + 20, g.y + 200);
  const bottom = Math.min(probe.at[1] + probe.size[1] - 20, g.y + g.stripY - 20);
  assert.ok(bottom > top, 'Probe needs visible space above the filmstrip');
  const outside = { x: (gaps[0][0] + gaps[0][1]) / 2, y: (top + bottom) / 2 };
  run('grim', ['/tmp/hypr-wallpaper-transparent-open.png']);
  ipc('close');
  await delay(600);
  run('grim', ['/tmp/hypr-wallpaper-transparent-closed.png']);
  ipc('open');
  await focusPreview();
  const before = probeState();
  await click(outside.x, outside.y);
  assert.equal(probeState().clicks, before.clicks + 1, 'transparent space passes clicks');
  const selected = state().selectedId;
  key('RIGHT');
  await delay(150);
  assert.equal(probeState().keys, before.keys + 1, 'underlying window receives keys');
  assert.equal(state().selectedId, selected);
  assert.equal(state().shown, true);
  await focusPreview();
  assert.equal(probeState().clicks, before.clicks + 1, 'preview captures clicks');
  key('HOME');
  await delay(300);
  assert.equal(state().selectedId, 0);
  assert.equal(probeState().keys, before.keys + 1, 'preview restores keyboard focus');
  await clickControl('settings');
  run('grim', ['/tmp/hypr-wallpaper-floating-settings.png']);
  await click(outside.x, outside.y);
  assert.equal(probeState().clicks, before.clicks + 2, 'settings do not block the desktop');
  await clickControl('settings');
  await delay(300);
  const frame = state().ui.preview;
  assert.ok(frame && frame.radius > 0, 'rounded preview is visible');
  const corner = [[1, 1], [-1, 1], [1, -1], [-1, -1]].map(([sx, sy]) => ({
    x: sx > 0 ? frame.x + 2 : frame.x + frame.width - 2,
    y: sy > 0 ? frame.y + 2 : frame.y + frame.height - 2,
    insideX: sx > 0 ? frame.x + frame.radius : frame.x + frame.width - frame.radius,
    insideY: sy > 0 ? frame.y + frame.radius : frame.y + frame.height - frame.radius,
  })).find(p => p.x > probe.at[0] + 4 && p.x < probe.at[0] + probe.size[0] - 4
    && p.y > probe.at[1] + 4 && p.y < probe.at[1] + probe.size[1] - 4);
  assert.ok(corner, 'the probe covers a rounded preview corner');
  const cornerClicks = probeState().clicks;
  await click(corner.x, corner.y);
  assert.equal(probeState().clicks, cornerClicks + 1, 'transparent rounded corner passes clicks');
  await click(corner.insideX, corner.insideY);
  assert.equal(probeState().clicks, cornerClicks + 1, 'image inside the rounded corner captures clicks');
  console.log('PASS transparent pointer regions, keyboard focus, and nonmodal settings');
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
}).finally(() => {
  if (testStarted) ipc('close');
  if (probeStarted) run('quickshell', ['-p', config, 'kill']);
  if (testStarted) dispatch(`hl.dsp.cursor.move({x=${pointer.x},y=${pointer.y}})`);
});

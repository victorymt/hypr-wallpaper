const path = require('node:path');
const fs = require('node:fs');
const os = require('node:os');
const { execFileSync, spawn } = require('node:child_process');

const run = (command, args) => execFileSync(command, args, { encoding: 'utf8', timeout: 10000 }).trim();
const config = path.resolve(__dirname, '../quickshell');
const ipc = method => run('quickshell', ['-p', config, 'ipc', 'call', 'wallpaper', method]);
const state = () => JSON.parse(ipc('status'));
const delay = ms => new Promise(resolve => setTimeout(resolve, ms));
const dispatch = expression => run('hyprctl', ['dispatch', expression]);
const key = (key, mods = '') => dispatch(`hl.dsp.send_shortcut({mods=${JSON.stringify(mods)},key=${JSON.stringify(key)}})`);
const layers = () => Object.values(JSON.parse(run('hyprctl', ['layers', '-j']))).flatMap(monitor => Object.values(monitor.levels).flat()).filter(layer => layer.namespace === 'hypr-wallpaper-ui');
let pointerBinary;
function preparePointer() {
  if (pointerBinary) return;
  const protocol = [process.env.HYPR_WALLPAPER_POINTER_PROTOCOL,
    '/usr/share/wlr-protocols/unstable/wlr-virtual-pointer-unstable-v1.xml',
    path.join(os.homedir(), 'Hyprland/protocols/wlr-virtual-pointer-unstable-v1.xml')].find(file => file && fs.existsSync(file));
  if (!protocol) throw new Error('Set HYPR_WALLPAPER_POINTER_PROTOCOL to wlr-virtual-pointer-unstable-v1.xml');
  const build = fs.mkdtempSync(path.join(os.tmpdir(), 'hypr-wallpaper-pointer-'));
  run('wayland-scanner', ['client-header', protocol, path.join(build, 'virtual-pointer.h')]);
  run('wayland-scanner', ['private-code', protocol, path.join(build, 'virtual-pointer.c')]);
  pointerBinary = path.join(build, 'pointer');
  run('cc', ['-Wall', '-Wextra', '-Werror', '-I', build, path.join(__dirname, 'native-pointer.c'),
    path.join(build, 'virtual-pointer.c'), '-lwayland-client', '-o', pointerBinary]);
}
async function pointerAction(x, y, moveOnly = false, endpoint = null) {
  preparePointer();
  const monitor = JSON.parse(run('hyprctl', ['monitors', '-j']))[0];
  const args = [x, y, Math.round(monitor.width / monitor.scale),
    Math.round(monitor.height / monitor.scale)].map(value => String(Math.round(value)));
  if (endpoint) {
    args.push('--drag', String(Math.round(endpoint.x)), String(Math.round(endpoint.y)));
  } else if (moveOnly) {
    args.push('--move-only');
  }
  run(pointerBinary, args);
  await delay(150);
}
const click = (x, y) => pointerAction(x, y);
const movePointer = (x, y) => pointerAction(x, y, true);
function holdPointer(x, y, holdMs = 1500) {
  preparePointer();
  const monitor = JSON.parse(run('hyprctl', ['monitors', '-j']))[0];
  const args = [x, y, monitor.width / monitor.scale, monitor.height / monitor.scale]
    .map(value => String(Math.round(value)));
  args.push('--move-only', '--hold-ms', String(Math.round(holdMs)));
  return spawn(pointerBinary, args, { stdio: ['ignore', 'ignore', 'inherit'] });
}
const drag = (x, y, endX, endY) => pointerAction(x, y, false, {x: endX, y: endY});
function geometry() {
  const g = layers()[0];
  const preferencesPath = state().configPath;
  const preferences = fs.existsSync(preferencesPath) ? JSON.parse(fs.readFileSync(preferencesPath, 'utf8')) : {};
  const h = g.h < 600 ? 96 : preferences.thumbnailHeight ?? 144;
  const scalePadding = Math.ceil(h * ((preferences.centerScale ?? 1.22) - 1) / 2);
  const waveSpace = Math.min(28, h * 0.18) + 2 * scalePadding + 20;
  return { ...g, stripY: g.h - h - waveSpace - (g.w < 1200 ? 112 : 64),
    controlsY: g.h - h - waveSpace - (g.w < 1200 ? 30 : 32),
    margin: g.w < 650 ? 16 : 28, gap: g.w < 650 ? 4 : 10,
    applyWidth: g.w < 650 ? 100 : 130 };
}
async function focusPreview() {
  await delay(350);
  const g = geometry();
  await click(g.x + g.w / 2, g.y + g.stripY / 2);
}
async function clickControl(control) {
  const actual = state().ui?.controls?.[control];
  if (actual) {
    if (!actual.enabled) throw new Error(`Control is disabled: ${control}`);
    await click(actual.x + actual.width / 2, actual.y + actual.height / 2);
    return;
  }
  const g = geometry();
  if (control === 'refresh') {
    const stripWidth = g.w - g.margin * 2;
    const padding = stripWidth < 650 ? 12 : 16;
    const spacing = stripWidth < 650 ? 8 : 14;
    const stacked = stripWidth < 1200;
    const width = stacked ? stripWidth - padding * 2 : Math.min(610, stripWidth * 0.42);
    await click(g.x + g.margin + padding + width - 18 - 36 - spacing,
      g.y + g.stripY + (stacked ? 26 : 32));
    return;
  }
  let offset = g.margin + 18;
  if (control === 'settings') offset += 36 + g.gap;
  if (control === 'favorite') offset += 2 * (36 + g.gap) + g.applyWidth + g.gap;
  await click(g.x + g.w - offset, g.y + g.controlsY);
}
module.exports = { run, ipc, state, delay, dispatch, key, click, drag, movePointer, holdPointer, geometry, focusPreview, clickControl };

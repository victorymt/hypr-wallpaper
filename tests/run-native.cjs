// Run native checks with a temporary library, preferences and fake Matugen.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { execFileSync, spawnSync } = require('node:child_process');

const root = path.resolve(__dirname, '..');
const config = path.join(root, 'quickshell');
const existing = spawnSync('quickshell', ['-p', config, 'ipc', 'call', 'wallpaper', 'status'], { encoding: 'utf8', timeout: 5000 });
assert.notEqual(existing.status, 0, 'Close the running picker with quickshell -p quickshell kill first');
const directory = fs.mkdtempSync('/tmp/hypr-wallpaper-native-');
const library = path.join(directory, 'library');
fs.mkdirSync(library);
const context = {};
vm.runInNewContext(fs.readFileSync(path.join(root, 'quickshell/data/Wallpapers.js'), 'utf8').replace('.pragma library', ''), context);
for (const item of context.entries) {
  const name = `${String(item.id).padStart(2, '0')}-${path.parse(item.name).name}.webp`;
  const destination = path.join(library, name);
  fs.copyFileSync(path.join(root, item.src), destination);
  if (process.argv.includes('--broken-image') && item.id === 15) fs.writeFileSync(destination, 'broken image');
}
const fake = path.join(directory, 'matugen');
fs.writeFileSync(fake, `#!${path.join(root, '.venv/bin/python')}\nimport json, os, sys, time\nfrom pathlib import Path\nwith open(os.environ['HYPR_WALLPAPER_TEST_LOG'], 'a') as output:\n    output.write(json.dumps(sys.argv[1:]) + '\\n')\ntime.sleep(0.6)\nsys.exit(int(Path(os.environ['HYPR_WALLPAPER_TEST_EXIT']).read_text()))\n`, { mode: 0o700 });
const exitFile = path.join(directory, 'exit-code');
fs.writeFileSync(exitFile, '0');
const environment = {
  ...process.env,
  HYPR_WALLPAPER_DIR: library,
  HYPR_WALLPAPER_CACHE: path.join(directory, 'cache'),
  HYPR_WALLPAPER_CONFIG: path.join(directory, 'ui.json'),
  HYPR_WALLPAPER_PYTHON: path.join(root, '.venv/bin/python'),
  HYPR_WALLPAPER_MATUGEN: fake,
  HYPR_WALLPAPER_TEST_LOG: path.join(directory, 'apply.jsonl'),
  HYPR_WALLPAPER_TEST_EXIT: exitFile,
};
const run = (command, args, timeout = 60000) => execFileSync(command, args, { cwd: root, env: environment, stdio: 'inherit', timeout });
let started = false;
try {
  run('./launch.sh', ['start']);
  started = true;
  if (!process.argv.includes('--passthrough')) run('node', ['tests/native-smoke.cjs', ...process.argv.slice(2)]);
  if (!process.argv.includes('--broken-image')) run('node', ['tests/native-passthrough.cjs']);
} finally {
  if (started) run('quickshell', ['-p', config, 'kill']);
  console.log(`Native test artifacts: ${directory}`);
}

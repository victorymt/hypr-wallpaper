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
if (process.argv.includes('--ui') || process.argv.includes('--ui-details')) {
  fs.writeFileSync(fake, fs.readFileSync(fake, 'utf8').replace('sys.exit(', "print('diagnostic ' * 1000 + ' UI diagnostic', file=sys.stderr)\nsys.exit("));
}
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
if (process.argv.includes('--ui-read-error')) fs.mkdirSync(environment.HYPR_WALLPAPER_CONFIG);
if (process.argv.includes('--backend-failure')) {
  const wrapper = path.join(directory, 'python-with-faults');
  const fixture = path.join(root, 'tests/backend-fault-fixture.py');
  fs.writeFileSync(wrapper, `#!${path.join(root, '.venv/bin/python')}\nimport runpy\nrunpy.run_path(${JSON.stringify(fixture)}, run_name='__main__')\n`, { mode: 0o700 });
  environment.HYPR_WALLPAPER_PYTHON = wrapper;
  environment.HYPR_WALLPAPER_TEST_REAL_PYTHON = path.join(root, '.venv/bin/python');
  environment.HYPR_WALLPAPER_TEST_CONTROL = path.join(directory, 'backend-mode');
  environment.HYPR_WALLPAPER_TEST_STARTS = path.join(directory, 'backend-starts.jsonl');
  fs.writeFileSync(environment.HYPR_WALLPAPER_TEST_CONTROL, 'scan-exit');
}
const run = (command, args, timeout = 60000) => execFileSync(command, args, { cwd: root, env: environment, stdio: 'inherit', timeout });
let started = false;
try {
  run('./launch.sh', ['start']);
  started = true;
  if (process.argv.some(arg => ['--ui', '--ui-read-error', '--ui-save-error', '--ui-details'].includes(arg))) {
    run('node', ['tests/native-ui.cjs', ...process.argv.slice(2)], 180000);
  } else if (process.argv.includes('--backend-failure')) {
    run('node', ['tests/native-backend-failure.cjs'], 90000);
  } else {
    if (!process.argv.includes('--passthrough')) run('node', ['tests/native-smoke.cjs', ...process.argv.slice(2)]);
    if (!process.argv.includes('--broken-image')) run('node', ['tests/native-passthrough.cjs']);
  }
} finally {
  if (started) run('quickshell', ['-p', config, 'kill']);
  console.log(`Native test artifacts: ${directory}`);
}

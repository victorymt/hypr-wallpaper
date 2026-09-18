const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const root = path.resolve(__dirname, '..');
const context = { window: {} };
vm.runInNewContext(fs.readFileSync(path.join(root, 'wallpapers.js'), 'utf8'), context);
const output = path.join(root, 'quickshell', 'data');
fs.mkdirSync(output, { recursive: true });
fs.writeFileSync(path.join(output, 'Wallpapers.js'), '.pragma library\n\nvar entries = ' + JSON.stringify(context.window.wallpapers, null, 2) + ';\n');

const lucide = require(path.join(root, 'assets', 'lucide.min.js'));
const names = ['Images', 'X', 'SlidersHorizontal', 'ChevronLeft', 'ChevronRight', 'ArrowLeft', 'ArrowRight', 'Check', 'Heart', 'Search', 'SearchX', 'Shuffle', 'RotateCcw', 'LoaderCircle', 'CircleAlert'];
function xml([name, attributes, children = []]) {
  const attrs = Object.entries(attributes).map(([key, value]) => `${key}="${String(value).replaceAll('&', '&amp;').replaceAll('"', '&quot;')}"`).join(' ');
  return `<${name} ${attrs}>${children.map(xml).join('')}</${name}>`;
}
const icons = Object.fromEntries(names.map(name => [name, xml(lucide.icons[name])]));
fs.writeFileSync(path.join(output, 'Icons.js'), '// Lucide 0.468.0, ISC license; generated from the bundled distribution.\n.pragma library\n\nvar icons = ' + JSON.stringify(icons, null, 2) + ';\n');

const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

module.exports = name => {
  const filename = path.join(__dirname, '../quickshell/services', name);
  const source = fs.readFileSync(filename, 'utf8').replace(/^\.pragma library\s*\n/, '');
  const context = vm.createContext({});
  vm.runInContext(source, context, { filename });
  return context;
};

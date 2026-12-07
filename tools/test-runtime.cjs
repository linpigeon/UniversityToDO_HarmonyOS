const fs = require('fs');
const path = require('path');

function typescriptPath() {
  try {
    return require.resolve('typescript');
  } catch (_) {}
  const candidates = [];
  if (process.env.DEVECO_STUDIO_HOME) {
    candidates.push(path.join(process.env.DEVECO_STUDIO_HOME, 'plugins', 'codelinter', 'node_modules', 'typescript'));
  }
  if (process.env.DEVECO_SDK_HOME) {
    candidates.push(path.resolve(process.env.DEVECO_SDK_HOME, '..', 'plugins', 'codelinter', 'node_modules', 'typescript'));
  }
  for (const candidate of candidates) {
    if (fs.existsSync(candidate)) return candidate;
  }
  throw new Error('未找到 TypeScript。请设置 DEVECO_STUDIO_HOME 为 DevEco Studio 安装目录，或安装 typescript。');
}

const ts = require(typescriptPath());
require.extensions['.ets'] = (module, filename) => {
  const source = fs.readFileSync(filename, 'utf8');
  const output = ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
  }).outputText;
  module._compile(output, filename);
};

module.exports = ts;

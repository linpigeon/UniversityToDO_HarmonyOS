const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');

const root = path.resolve(__dirname, '..');
const tests = fs.readdirSync(path.join(root, 'tests')).filter((name) => name.endsWith('.test.cjs')).sort();
if (tests.length === 0) throw new Error('tests 目录中没有测试');
let failed = 0;
for (const name of tests) {
  process.env.DEVECO_SDK_HOME = process.env.DEVECO_SDK_HOME || '';
  const result = spawnSync(process.execPath, [path.join(root, 'tests', name)], {
    cwd: root,
    env: process.env,
    stdio: 'inherit'
  });
  if (result.status !== 0) failed++;
}
if (failed > 0) {
  console.error(`${failed} 个测试文件失败`);
  process.exit(1);
}
console.log(`全部 ${tests.length} 个测试文件通过`);

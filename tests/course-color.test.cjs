require('../tools/test-runtime.cjs');
const assert = require('assert');
const { courseColorIndex, coursePaletteFor } = require('../entry/src/main/ets/service/CourseColor.ets');

const hexRegex = /^#[0-9A-F]{6}$/;
const samples = [
  '',
  '高等数学',
  '大学英语',
  '信号与系统',
  '数据结构与算法',
  '操作系统',
  'Linear Algebra',
  '机器学习导论',
  '软件工程',
  '计算机网络'
];

for (const name of samples) {
  const idx = courseColorIndex(name);
  assert.ok(Number.isInteger(idx) && idx >= 0 && idx <= 7, `index out of range for "${name}": ${idx}`);
  assert.strictEqual(courseColorIndex(`  ${name}  `), idx);

  const light = coursePaletteFor(name, false);
  const dark = coursePaletteFor(name, true);
  assert.match(light.fill, hexRegex);
  assert.match(light.accent, hexRegex);
  assert.match(light.text, hexRegex);
  assert.match(dark.fill, hexRegex);
  assert.match(dark.accent, hexRegex);
  assert.match(dark.text, hexRegex);
  assert.notStrictEqual(light.fill, dark.fill);
  assert.notStrictEqual(light.text, dark.text);
}

assert.strictEqual(courseColorIndex(''), 0);
assert.strictEqual(coursePaletteFor('信号与系统', false).fill, coursePaletteFor('  信号与系统 ', false).fill);
assert.strictEqual(coursePaletteFor('信号与系统', true).accent, coursePaletteFor('  信号与系统 ', true).accent);

console.log('课程调色板与 FNV-1a 哈希测试通过');

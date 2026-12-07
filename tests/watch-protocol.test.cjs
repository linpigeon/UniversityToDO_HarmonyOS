require('../tools/test-runtime.cjs');
const Module = require('module');
const assert = require('assert');
const fs = require('fs');
const path = require('path');
const vm = require('vm');

const originalLoad = Module._load;
Module._load = function(name, ...args) {
  if (name === '@kit.ArkTS') {
    return {
      util: {
        TextEncoder: class { encodeInto(value) { return new TextEncoder().encode(value); } },
        TextDecoder: class { decodeToString(value) { return new TextDecoder().decode(value); } }
      }
    };
  }
  if (name.startsWith('@kit.')) return {};
  return originalLoad.call(this, name, ...args);
};

const {
  WATCH_MAX_MESSAGE_BYTES,
  encodeWatchPackets
} = require('../entry/src/main/ets/service/WatchSyncService.ets');

// Load wear-lite.js reassembleMessage in a sandbox to test end-to-end phone -> watch chunking
const wearLiteSource = fs.readFileSync(
  path.join(__dirname, '..', 'watch', 'entry', 'src', 'main', 'js', 'MainAbility', 'pages', 'wear-lite.js'),
  'utf8'
);
const transformedWearLite = wearLiteSource
  .replace(/^\s*import\s+wearengine\s+from\s+['"]@system\.wearengine['"];?\s*$/m, 'const wearengine = {};')
  .replace(/\bexport\s+function\s+/g, 'function ')
  + '\n;moduleExports.reassembleMessage = reassembleMessage;';
const sandbox = { moduleExports: {}, Date, JSON, Object, Math };
vm.runInNewContext(transformedWearLite, sandbox);
const { reassembleMessage } = sandbox.moduleExports;

// 1. Small payload <= 960B stays a single packet (100% backwards-compatible)
const smallSnapshot = JSON.stringify({
  v: 1,
  type: 'snapshot',
  at: 1760000000000,
  classes: [{ name: '高等数学', location: '一教101', start: '08:00', end: '09:40' }],
  todos: [{ id: 't1', title: '作业一', course: '高数', due: 1760003600000 }],
  totalTodos: 1,
  truncated: false
});
const smallPackets = encodeWatchPackets(smallSnapshot, WATCH_MAX_MESSAGE_BYTES, 'pkt-small');
assert.strictEqual(smallPackets.length, 1);
assert.strictEqual(smallPackets[0], smallSnapshot);
assert.ok(Buffer.byteLength(smallPackets[0], 'utf8') <= WATCH_MAX_MESSAGE_BYTES);
assert.strictEqual(reassembleMessage(smallPackets[0]), smallSnapshot);

// 2. Large payload with CJK, quotes, backslashes, and emojis (surrogate pairs) > 960B splits cleanly
const largeSnapshot = JSON.stringify({
  v: 1,
  type: 'snapshot',
  at: 1760000000000,
  classes: [
    { name: '信号与系统 "实验" \\A', location: '六教 M206 📚', start: '08:00', end: '09:40' },
    { name: '数据结构与算法分析', location: '四教 A302', start: '10:00', end: '11:40' },
    { name: '计算机组成原理与体系结构', location: '五教 B105', start: '14:00', end: '15:40' },
    { name: '大学英语高级视听说', location: '外语楼 401', start: '16:00', end: '17:40' }
  ],
  todos: Array.from({ length: 6 }, (_, idx) => ({
    id: `ykt:course-${idx}:homework-${idx}:1234567890`,
    title: `第 ${idx + 1} 次综合实验报告 "含引号\\转义" 🎯 与复习提纲总结`,
    course: `专业核心课程 ${idx + 1}`,
    due: 1760003600000 + idx * 3600000
  })),
  totalTodos: 12,
  truncated: true
});
assert.ok(Buffer.byteLength(largeSnapshot, 'utf8') > WATCH_MAX_MESSAGE_BYTES);

const chunks = encodeWatchPackets(largeSnapshot, WATCH_MAX_MESSAGE_BYTES, 'pkt-large');
assert.ok(chunks.length >= 2, `expected multi-chunk split, got ${chunks.length}`);
for (let index = 0; index < chunks.length; index++) {
  const bytes = Buffer.byteLength(chunks[index], 'utf8');
  assert.ok(bytes <= WATCH_MAX_MESSAGE_BYTES, `chunk ${index} exceeded ${WATCH_MAX_MESSAGE_BYTES}B: ${bytes}B`);
  const envelope = JSON.parse(chunks[index]);
  assert.strictEqual(envelope.v, 1);
  assert.strictEqual(envelope.type, 'chunk');
  assert.strictEqual(envelope.id, 'pkt-large');
  assert.strictEqual(envelope.i, index);
  assert.strictEqual(envelope.n, chunks.length);
  // Ensure no broken UTF-16 surrogate halves at chunk boundaries
  assert.strictEqual(envelope.d.includes('\uFFFD'), false);
}

// 3. Reassembly (even out-of-order!) reproduces the exact original snapshot string
const outOfOrder = chunks.slice().reverse();
let reassembled = null;
for (let idx = 0; idx < outOfOrder.length; idx++) {
  const out = reassembleMessage(outOfOrder[idx]);
  if (idx < outOfOrder.length - 1) {
    assert.strictEqual(out, null);
  } else {
    reassembled = out;
  }
}
assert.strictEqual(reassembled, largeSnapshot);
assert.deepStrictEqual(JSON.parse(reassembled), JSON.parse(largeSnapshot));

console.log('手表分片协议、UTF-8 字节上限与乱序重组测试通过');

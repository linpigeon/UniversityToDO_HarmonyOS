require('../tools/test-runtime.cjs');
const Module = require('module');
const assert = require('assert');
const original = Module._load;
Module._load = function(name, ...args) {
  if (name.startsWith('@kit.')) return {};
  return original.call(this, name, ...args);
};
const { ElectricityService } = require('../entry/src/main/ets/service/ElectricityService.ets');

assert.throws(() => ElectricityService.parseRooms('<html>error</html>'), /非 JSON/);
assert.throws(() => ElectricityService.parseRooms(JSON.stringify({ code_: -1, body: '{}' })), /错误/);
assert.throws(() => ElectricityService.parseRooms(JSON.stringify({ code_: 0 })), /缺少房间/);
assert.throws(() => ElectricityService.parseRooms(JSON.stringify({ code_: 0, body: 'bad-json' })), /解析失败/);

const rooms = ElectricityService.parseRooms(JSON.stringify({
  code_: 0,
  body: JSON.stringify({
    roomlist: [{
      roomfullname: '1号楼101',
      roomverify: 'r-101',
      detaillist: [{ odd: '42.5', use: '100', status: 1 }]
    }]
  })
}));
assert.strictEqual(rooms.length, 1);
assert.strictEqual(rooms[0].roomName, '1号楼101');
assert.strictEqual(rooms[0].odd, 42.5);
console.log('电费响应校验与异常抛出测试通过');

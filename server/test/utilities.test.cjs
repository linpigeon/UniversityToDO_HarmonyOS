const test = require('node:test');
const assert = require('node:assert/strict');
const { parseElectricityRooms, parseWaterBills, UtilityClient, WATER_URL } = require('../src/utilities.cjs');

test('电费解析嵌套房间和单房间数据', () => {
  const nested = JSON.stringify({
    code_: 0,
    body: JSON.stringify({ roomlist: [{ roomfullname: '一栋 101', roomverify: 'room-1', detaillist: [{ odd: '8.5', use: '12', status: '1' }] }] })
  });
  assert.deepEqual(parseElectricityRooms(nested), [{ roomName: '一栋 101', roomVerify: 'room-1', odd: 8.5, use: 12, status: 1 }]);
  const single = JSON.stringify({ code_: '0', body: JSON.stringify({ roomfullname: '二栋 202', roomverify: 'room-2', odd: 30, use: 4, status: 1 }) });
  assert.equal(parseElectricityRooms(single)[0].roomVerify, 'room-2');
  assert.throws(() => parseElectricityRooms('not-json'), /有效 JSON/);
  assert.throws(() => parseElectricityRooms(JSON.stringify({ code_: -1, body: '{}' })), /返回异常/);
  assert.throws(() => parseElectricityRooms(JSON.stringify({ code_: 0, body: 'bad-inner-json' })), /解析失败/);
});

test('水费 HTML 表格解析账期、水型、用量和费用', () => {
  const bills = parseWaterBills('<table><tbody><tr><td></td><td></td><td></td><td></td><td></td><td></td><td></td></tr><tr><td>12</td><td>三栋 303</td><td>冷水</td><td>2026-10-01</td><td>2026-10-31</td><td>4.5</td><td>18.20</td></tr></tbody></table>');
  assert.deepEqual(bills, [{ sequence: 12, roomNumber: '三栋 303', waterType: '冷水', startDate: '2026-10-01', endDate: '2026-10-31', usage: 4.5, fee: 18.2 }]);
  assert.throws(() => parseWaterBills('<table><tr><td></td><td>101</td><td>冷水</td><td>a</td><td>b</td><td></td><td></td></tr></table>'), /未读取到账单/);
  assert.throws(() => parseWaterBills('<title>登录</title>'), /登录态/);
  assert.throws(() => parseWaterBills('<html></html>'), /未读取到账单/);
});

test('水费客户端只发送规范化会话并读取表格', async () => {
  let captured;
  const client = new UtilityClient(async (url, options) => {
    captured = { url, options };
    return {
      ok: true,
      status: 200,
      url: WATER_URL,
      text: async () => '<tr><td>1</td><td>101</td><td>热水</td><td>2026-11-01</td><td>2026-11-30</td><td>2</td><td>10</td></tr>'
    };
  });
  const bills = await client.fetchWaterBills('a=1; b=中文');
  assert.equal(bills.length, 1);
  assert.equal(captured.options.headers.Cookie, 'a=1;b=%E4%B8%AD%E6%96%87');

  const unauthorizedClient = new UtilityClient(async () => ({
    ok: false,
    status: 401,
    url: WATER_URL,
    text: async () => 'Unauthorized'
  }));
  await assert.rejects(() => unauthorizedClient.fetchWaterBills('a=1'), /统一认证登录态已失效/);
});

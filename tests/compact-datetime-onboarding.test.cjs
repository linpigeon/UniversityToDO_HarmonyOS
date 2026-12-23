require('../tools/test-runtime.cjs');
const fs = require('fs');
const path = require('path');
const assert = require('assert');

const {
  WEEKDAY_LABELS,
  COMPACT_TIME_PRESETS,
  buildMonthCalendarGrid,
  shiftCalendarMonth,
  stepHour,
  stepMinute,
  composeDateTimeString,
  parseCompactDateTime,
  quickDateString
} = require('../entry/src/main/ets/service/CompactDateTime.ets');

// 1. 星期与快捷时间预设常量
assert.deepStrictEqual(WEEKDAY_LABELS, ['一', '二', '三', '四', '五', '六', '日']);
assert.deepStrictEqual(
  COMPACT_TIME_PRESETS.map((item) => [item.label, item.hour, item.minute]),
  [
    ['09:00', 9, 0],
    ['12:00', 12, 0],
    ['18:00', 18, 0],
    ['23:59', 23, 59]
  ]
);

// 2. 2026-12 月历网格（2026-12-01 为周二，前置 1 天 2026-11-30 周一）
const decToday = new Date(2026, 11, 19, 10, 30, 0);
const decGrid = buildMonthCalendarGrid(2026, 12, decToday);
assert.strictEqual(decGrid.length, 42);
assert.strictEqual(decGrid[0].dateKey, '2026-11-30');
assert.strictEqual(decGrid[0].inCurrentMonth, false);
assert.strictEqual(decGrid[1].dateKey, '2026-12-01');
assert.strictEqual(decGrid[1].inCurrentMonth, true);
assert.strictEqual(decGrid.filter((cell) => cell.inCurrentMonth).length, 31);
assert.strictEqual(decGrid.filter((cell) => cell.isToday).length, 1);
assert.strictEqual(decGrid.find((cell) => cell.isToday).dateKey, '2026-12-19');

// 3. 2024-02 闰年月历网格（2024-02-01 为周四，前置 3 天，含 2024-02-29）
const febGrid = buildMonthCalendarGrid(2024, 2, new Date(2024, 1, 29, 8, 0, 0));
assert.strictEqual(febGrid.length, 42);
assert.strictEqual(febGrid[0].dateKey, '2024-01-29');
assert.strictEqual(febGrid[3].dateKey, '2024-02-01');
assert.strictEqual(febGrid.filter((cell) => cell.inCurrentMonth).length, 29);
assert.ok(febGrid.some((cell) => cell.dateKey === '2024-02-29' && cell.inCurrentMonth && cell.isToday));

// 4. 月份切换（跨年 12->1, 1->12）
assert.deepStrictEqual(shiftCalendarMonth(2026, 12, 1), [2027, 1]);
assert.deepStrictEqual(shiftCalendarMonth(2026, 1, -1), [2025, 12]);
assert.deepStrictEqual(shiftCalendarMonth(2026, 6, 2), [2026, 8]);

// 5. 小时与分钟循环步进
assert.strictEqual(stepHour(0, -1), 23);
assert.strictEqual(stepHour(23, 1), 0);
assert.strictEqual(stepHour(14, 1), 15);
assert.strictEqual(stepMinute(0, -5), 55);
assert.strictEqual(stepMinute(55, 5), 0);
assert.strictEqual(stepMinute(59, 1), 0);
assert.strictEqual(stepMinute(0, -1), 59);

// 6. 快捷日期、组合格式化与解析
const baseNow = new Date(2026, 11, 19, 10, 15, 30);
assert.strictEqual(quickDateString(baseNow, 0, 18, 0), '2026-12-19 18:00');
assert.strictEqual(quickDateString(baseNow, 1, 9, 0), '2026-12-20 09:00');
assert.strictEqual(quickDateString(baseNow, 7, 23, 59), '2026-12-26 23:59');
assert.strictEqual(composeDateTimeString(2026, 12, 19, 9, 5), '2026-12-19 09:05');

const parsed = parseCompactDateTime('2026-12-19 09:05');
assert.ok(parsed !== null);
assert.strictEqual(parsed.year, 2026);
assert.strictEqual(parsed.month, 12);
assert.strictEqual(parsed.day, 19);
assert.strictEqual(parsed.hour, 9);
assert.strictEqual(parsed.minute, 5);
assert.strictEqual(parseCompactDateTime('invalid'), null);
assert.strictEqual(parseCompactDateTime('2026-02-30 10:00'), null);

// 7. 静态校验 OnboardingView.ets / TodoEditor.ets / Index.ets / SettingsView.ets / SidebarView.ets
const root = path.resolve(__dirname, '..');
const onboardingSrc = fs.readFileSync(path.join(root, 'entry/src/main/ets/view/OnboardingView.ets'), 'utf8');
assert.ok(onboardingSrc.includes('[0, 1, 2, 3, 4]'), '应包含 5 段可点击步骤条');
assert.ok(onboardingSrc.includes('步骤 ${this.step + 1} / 5'), '应包含 5 步计数器');
for (const target of ['accounts', 'timetable', 'portal', 'cloudsync']) {
  assert.ok(onboardingSrc.includes(`'${target}'`), `OnboardingView 应包含直达目标 ${target}`);
}
for (const complianceText of [
  '应用名称：UniversityToDo',
  '开发者：Linpigeon、Max',
  '公司 / 运营主体：老牧师',
  '先本地使用',
  '跳过登录，先本地使用',
  '《用户协议》',
  '《隐私政策》'
]) {
  assert.ok(onboardingSrc.includes(complianceText), `OnboardingView 必须保留合规文案：${complianceText}`);
}

const todoEditorSrc = fs.readFileSync(path.join(root, 'entry/src/main/ets/view/TodoEditor.ets'), 'utf8');
assert.ok(todoEditorSrc.includes('CompactDateTimePicker'), 'TodoEditor 应集成 CompactDateTimePicker');
assert.ok(todoEditorSrc.includes('activePicker'), 'TodoEditor 应使用 activePicker 互斥展开');
assert.ok(!todoEditorSrc.includes('DatePickerDialog') && !todoEditorSrc.includes('TimePickerDialog'),
  'TodoEditor 不应再使用独立 DatePickerDialog/TimePickerDialog');

const indexSrc = fs.readFileSync(path.join(root, 'entry/src/main/ets/pages/Index.ets'), 'utf8');
assert.ok(indexSrc.includes('handleOnboardingAction'), 'Index.ets 应实现 handleOnboardingAction');
assert.ok(indexSrc.includes('onJumpAction'), 'Index.ets 应传递 onJumpAction 至 OnboardingView');

const settingsSrc = fs.readFileSync(path.join(root, 'entry/src/main/ets/view/SettingsView.ets'), 'utf8');
assert.ok(settingsSrc.includes("accessibilityText('新手向导')"), 'SettingsView 顶栏应包含新手向导帮助按钮');
assert.ok(settingsSrc.includes('5 步了解平台绑定、课表水电、全站搜索、信息门户与三端云同步'));

const sidebarSrc = fs.readFileSync(path.join(root, 'entry/src/main/ets/view/SidebarView.ets'), 'utf8');
assert.ok(sidebarSrc.includes('onTutorial') && sidebarSrc.includes("accessibilityText('新手向导')"),
  'SidebarView 应支持随时重看新手向导');

console.log('紧凑日期时间选择器与 5 步新手向导测试通过');

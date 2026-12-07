require('../tools/test-runtime.cjs');
const assert = require('assert');
const { onboardingInitialState } = require('../entry/src/main/ets/service/OnboardingState.ets');
assert.strictEqual(onboardingInitialState('', false), 'pending');
assert.strictEqual(onboardingInitialState('', true), 'done');
assert.strictEqual(onboardingInitialState('pending', true), 'pending');
assert.strictEqual(onboardingInitialState('done', false), 'done');
console.log('新手引导测试通过');

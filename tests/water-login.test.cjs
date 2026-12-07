require('../tools/test-runtime.cjs');
const assert = require('assert');
const { waterLoginScript } = require('../entry/src/main/ets/service/WaterLoginScript.ets');
const script = waterLoginScript('a";alert(1);//', 'p\\\'ass');
assert.ok(script.includes("location.hostname!=='sos.zcst.edu.cn'"));
assert.ok(script.includes('a\\\";alert(1);//'));
assert.ok(script.includes('submitted'));
assert.ok(!script.includes('console.log'));
console.log('统一认证登录脚本安全测试通过');

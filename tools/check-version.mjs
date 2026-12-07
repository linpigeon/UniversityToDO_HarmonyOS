import fs from 'node:fs';
import path from 'node:path';
import process from 'node:process';

const project = path.resolve(import.meta.dirname, '..');
const sourceRoot = process.env.UNIVERSITY_TODOS_ROOT ?? path.resolve(project, '../UniversityToDo');
const propsPath = path.join(sourceRoot, 'Directory.Build.props');
const props = fs.readFileSync(propsPath, 'utf8');
const version = props.match(/<Version>(\d+\.\d+\.\d+)<\/Version>/)?.[1];
if (!version) {
  throw new Error(`无法从 ${propsPath} 读取 Version`);
}
const [major, minor, patch] = version.split('.').map(Number);
const expectedCode = major * 10000 + minor * 100 + patch;
const files = ['AppScope/app.json5', 'watch/AppScope/app.json5'];
for (const file of files) {
  const config = JSON.parse(fs.readFileSync(path.join(project, file), 'utf8'));
  if (config.app.versionName !== version || config.app.versionCode !== expectedCode) {
    throw new Error(`${file} 版本不一致：期望 ${version} / ${expectedCode}，实际 ${config.app.versionName} / ${config.app.versionCode}`);
  }
}
const settings = fs.readFileSync(path.join(project, 'entry/src/main/ets/view/SettingsView.ets'), 'utf8');
if (!settings.includes(`HarmonyOS 原生版 · v${version}`)) {
  throw new Error(`设置页版本不是 ${version}`);
}
console.log(`版本校验通过：${version} / ${expectedCode}`);

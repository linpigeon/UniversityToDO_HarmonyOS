import { appTasks } from '@ohos/hvigor-ohos-plugin';
import { existsSync, readFileSync } from 'fs';
import { resolve } from 'path';

const signingPath = resolve(process.cwd(), 'signing.local.json');
const signingConfig = existsSync(signingPath) ? JSON.parse(readFileSync(signingPath, 'utf8')) : undefined;

export default {
  system: appTasks,
  plugins: [],
  config: {
    ohos: {
      overrides: {
        signingConfig: signingConfig
      }
    }
  }
}

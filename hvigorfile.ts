import { appTasks } from '@ohos/hvigor-ohos-plugin';
import { existsSync, readFileSync } from 'fs';
import { resolve } from 'path';

const signingPath = resolve(process.cwd(), 'signing.local.json');
const signingConfig = existsSync(signingPath) ? JSON.parse(readFileSync(signingPath, 'utf8')) : undefined;
if (signingConfig?.material) {
  if (process.env.HARMONYOS_PROFILE) {
    signingConfig.material.profile = process.env.HARMONYOS_PROFILE;
  } else if (!signingConfig.material.profile) {
    signingConfig.material.profile = resolve(process.cwd(), 'lin3Debug.p7b');
  }
}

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

import { legacyAppTasks } from '@ohos/hvigor-ohos-plugin';
import { existsSync, readFileSync } from 'fs';
import { resolve } from 'path';

const localSigningPath = resolve(process.cwd(), 'signing.local.json');
const sharedSigningPath = resolve(process.cwd(), '../signing.local.json');
const signingPath = existsSync(localSigningPath) ? localSigningPath : sharedSigningPath;
const signingConfig = existsSync(signingPath) ? JSON.parse(readFileSync(signingPath, 'utf8')) : undefined;
if (signingConfig?.material && process.env.HARMONYOS_PROFILE) {
  signingConfig.material.profile = process.env.HARMONYOS_PROFILE;
}

export default {
  system: legacyAppTasks,
  plugins: [],
  config: {
    ohos: {
      overrides: {
        signingConfig: signingConfig
      }
    }
  }
}

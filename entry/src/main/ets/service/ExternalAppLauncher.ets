import { bundleManager, common, Want } from '@kit.AbilityKit';
import { TodoSource } from '../model/TodoItem';

export class ExternalAppLaunchPlan {
  mode: string = 'browser';
  schemeUri: string = '';
  bundleName: string = '';
  abilityName: string = '';
  fallbackUrl: string = '';
}

function isSafeHttpUrl(rawUrl: string): boolean {
  const lower = rawUrl.trim().toLowerCase();
  return lower.startsWith('https://') || lower.startsWith('http://');
}

export function externalAppButtonLabel(source: TodoSource): string {
  switch (source) {
    case TodoSource.Chaoxing:
      return '打开学习通';
    case TodoSource.Ykt:
      return '打开雨课堂';
    case TodoSource.Pigai:
      return '打开批改网';
    default:
      return '打开原页面';
  }
}

export function resolveExternalAppLaunchPlan(source: TodoSource, fallbackUrl: string): ExternalAppLaunchPlan {
  const plan = new ExternalAppLaunchPlan();
  plan.fallbackUrl = (fallbackUrl ?? '').trim();
  if (source === TodoSource.Chaoxing) {
    plan.mode = 'scheme';
    plan.schemeUri = 'cxstudy://';
    return plan;
  }
  if (source === TodoSource.Ykt) {
    plan.mode = 'ability';
    plan.bundleName = 'com.xuetangx.ykt.hos';
    plan.abilityName = 'EntryAbility';
    return plan;
  }
  plan.mode = 'browser';
  return plan;
}

export async function openSourceAppOrFallback(
  context: common.UIAbilityContext | null,
  source: TodoSource,
  fallbackUrl: string
): Promise<string> {
  if (context === null) {
    return '';
  }
  const plan = resolveExternalAppLaunchPlan(source, fallbackUrl);
  if (plan.mode === 'scheme') {
    try {
      const canOpen = bundleManager.canOpenLink(plan.schemeUri);
      if (canOpen) {
        await context.openLink(plan.schemeUri, { appLinkingOnly: false });
        return 'app';
      }
    } catch (_) {
    }
    if (isSafeHttpUrl(plan.fallbackUrl)) {
      try {
        await context.openLink(plan.fallbackUrl);
        return 'browser';
      } catch (_) {
      }
    }
    return '';
  }

  if (plan.mode === 'ability') {
    try {
      const want: Want = {
        bundleName: plan.bundleName,
        abilityName: plan.abilityName
      };
      await context.startAbility(want);
      return 'app';
    } catch (_) {
    }
    if (isSafeHttpUrl(plan.fallbackUrl)) {
      try {
        await context.openLink(plan.fallbackUrl);
        return 'browser';
      } catch (_) {
      }
    }
    return '';
  }

  if (isSafeHttpUrl(plan.fallbackUrl)) {
    try {
      await context.openLink(plan.fallbackUrl);
      return 'browser';
    } catch (_) {
    }
  }
  return '';
}

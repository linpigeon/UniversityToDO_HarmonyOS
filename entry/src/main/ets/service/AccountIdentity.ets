import { webview } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppStore } from '../viewmodel/AppStore';

export function captureAccountIdentity(controller: webview.WebviewController, store: AppStore, source: string): void {
  let allowed = '';
  if (source === 'jw') {
    const match = /^https:\/\/([^\/:?#]+)/i.exec(store.settings.jwUrl);
    if (!match) return;
    allowed = match[1].toLowerCase();
  } else if (source === 'ykt') allowed = 'yuketang.cn';
  else if (source === 'chaoxing') allowed = 'chaoxing.com';
  else if (source === 'pigai') allowed = 'pigai.org';
  else return;
  const script = `(()=>{var h=location.hostname.toLowerCase(),a=${JSON.stringify(allowed)};` +
    `if(!(h===a||(${source === 'jw' ? 'false' : 'true'}&&h.endsWith('.'+a))))return '';` +
    `if(document.querySelector('input[type=password]'))return '';` +
    `var ss=['#yhmc','#userName','#username','#xsmc','.user-name','.username','.userName','.user_name',` +
    ` '[data-user-name]'];for(var i=0;i<ss.length;i++){var e=document.querySelector(ss[i]);` +
    `if(!e)continue;var v=(e.getAttribute('data-user-name')||e.textContent||'').trim()` +
    `.replace(/^(姓名|用户名|欢迎您|欢迎)[:：\\s]*/,'').replace(/[，,！!].*$/,'').trim();` +
    `if(v&&v.length<=40&&!/^(登录|退出|个人中心|用户|未登录)$/.test(v))return v;}return '';})()`;
  try {
    controller.runJavaScript(script, (error: BusinessError, raw: string) => {
      if (error || !raw) return;
      let value = raw;
      try { value = JSON.parse(raw) as string; } catch (_) {}
      if (typeof value === 'string' && value.trim().length > 0) {
        store.setIdentityName(source, value).catch(() => {});
      }
    });
  } catch (_) {}
}

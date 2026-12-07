export function waterLoginScript(account: string, password: string): string {
  const accountLiteral = JSON.stringify(account);
  const passwordLiteral = JSON.stringify(password);
  return `(()=>{if(location.protocol!=='https:'||location.hostname!=='sos.zcst.edu.cn')return 'wrong';` +
    `var a=document.querySelector('input[placeholder="请输入学工号"]');` +
    `var p=document.querySelector('input[placeholder="请输入密码"]');` +
    `var b=Array.from(document.querySelectorAll('button')).find(x=>(x.textContent||'').includes('登'));` +
    `if(!a||!p||!b)return 'not-ready';a.value=${accountLiteral};p.value=${passwordLiteral};` +
    `a.dispatchEvent(new Event('input',{bubbles:true}));p.dispatchEvent(new Event('input',{bubbles:true}));` +
    `a.dispatchEvent(new Event('change',{bubbles:true}));p.dispatchEvent(new Event('change',{bubbles:true}));` +
    `b.click();return 'submitted';})()`;
}

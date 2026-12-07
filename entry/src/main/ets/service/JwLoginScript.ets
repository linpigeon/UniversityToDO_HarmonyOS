export function jwLoginScript(account: string, password: string, expectedHost: string): string {
  const accountLiteral = JSON.stringify(account);
  const passwordLiteral = JSON.stringify(password);
  const hostLiteral = JSON.stringify(expectedHost);
  return `(()=>{if(location.protocol!=='https:'||location.hostname!==${hostLiteral})return 'wrong';` +
    `var a=document.querySelector('input[name="account"],input[name="accountNumber"],input[name="username"],` +
    `input[name="loginName"],input[name="USER_ID"],input[name="STUDENT_ID"],input[name="uname"],` +
    `input[name="userName"],input[type="text"],input[type="tel"]');var p=document.querySelector('input[type="password"]');` +
    `if(!a||!p)return 'not-ready';a.value=${accountLiteral};p.value=${passwordLiteral};` +
    `a.dispatchEvent(new Event('input',{bubbles:true}));p.dispatchEvent(new Event('input',{bubbles:true}));` +
    `a.dispatchEvent(new Event('change',{bubbles:true}));p.dispatchEvent(new Event('change',{bubbles:true}));` +
    `return 'filled';})()`;
}

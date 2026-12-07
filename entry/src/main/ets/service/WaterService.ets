import { WaterBill } from '../model/Utility';

export class WaterService {
  static readonly pageUrl: string =
    'https://mapp.zcst.edu.cn/_web/_apps/lightapp/waterCharges/mobile/permit/pc/pub/index.jsp';

  static readonly resetScript: string =
    '(()=>{window.__utWaterState=null;window.__utWaterLatest=0;return "ok";})()';

  static readonly readyScript: string = `(()=>{
    if(location.host!=='mapp.zcst.edu.cn')return 'login';
    const rows=Array.from(document.querySelectorAll('table tbody tr'));
    if(rows.length===0)return 'empty';
    const norm=function(s){
      const t=(s||'').trim();
      let m=/^(\\d{4})[-/.年](\\d{1,2})[-/.月](\\d{1,2})/.exec(t);
      if(m)return m[1]+'-'+('0'+m[2]).slice(-2)+'-'+('0'+m[3]).slice(-2);
      m=/^(\\d{4})(\\d{2})(\\d{2})(?:\\D|$)/.exec(t);
      if(m)return m[1]+'-'+m[2]+'-'+m[3];
      return '';
    };
    const rowDate=function(r){
      const cells=r&&r.cells?Array.from(r.cells):[];
      return norm(cells[4]?cells[4].innerText:'')||norm(cells[3]?cells[3].innerText:'');
    };
    const sig=rows.map(function(r){
      return Array.from(r.cells||[]).map(function(c){return (c.innerText||'').trim();}).join('|');
    }).join('||');
    let target=null,max=0,cur=0;
    document.querySelectorAll('.paginate_button').forEach(function(a){
      const n=parseInt((a.textContent||'').trim(),10);
      if(Number.isFinite(n)){
        if(n>max){max=n;target=a;}
        if(a.classList.contains('current'))cur=n;
      }
    });
    if(!window.__utWaterState){
      const firstDate=rowDate(rows[0]);
      const lastDate=rowDate(rows[rows.length-1]);
      if((firstDate&&lastDate&&firstDate>lastDate)||max<=1||cur===max){
        window.__utWaterState={target:cur||1,clickedAt:Date.now(),beforeSig:sig,stayed:true};
        return 'ready';
      }
      window.__utWaterState={target:max,clickedAt:Date.now(),beforeSig:sig,stayed:false};
      if(target)target.click();
      return 'paging';
    }
    const st=window.__utWaterState;
    if(!st.stayed){
      if(max>st.target&&target){
        st.target=max;
        st.clickedAt=Date.now();
        st.beforeSig=sig;
        target.click();
        return 'paging';
      }
      if(cur>0&&cur!==st.target&&Date.now()-st.clickedAt<6000)return 'waiting';
      if(sig===st.beforeSig&&Date.now()-st.clickedAt<2500)return 'waiting';
    }
    return 'ready';
  })()`;

  static readonly readTableScript: string = '(()=>JSON.stringify(Array.from(' +
    "document.querySelectorAll('table tbody tr')" +
    ').map(r=>Array.from(r.cells).map(c=>(c.innerText||"").trim()))))()';

  static readonly previousPageScript: string = `(()=>{
    const buttons=Array.from(document.querySelectorAll('.paginate_button.previous'));
    const target=buttons.find(a=>!a.classList.contains('disabled')&&a.getAttribute('aria-disabled')!=='true');
    if(!target)return 'done';
    target.click();
    return 'previous';
  })()`;

  static parsePage(raw: string): WaterBill[] {
    let normalized = raw.trim();
    if (normalized.startsWith('"')) {
      try {
        normalized = JSON.parse(normalized) as string;
      } catch (_) {
        return [];
      }
    }
    let rows: string[][];
    try {
      rows = JSON.parse(normalized) as string[][];
    } catch (_) {
      return [];
    }
    const bills: WaterBill[] = [];
    for (const row of rows) {
      if (row.length < 7) {
        continue;
      }
      const sequence = Number(row[0].trim());
      const usage = Number(row[5].trim());
      const fee = Number(row[6].trim());
      if (!Number.isFinite(sequence) || !Number.isFinite(usage) || !Number.isFinite(fee)) {
        continue;
      }
      const bill = new WaterBill();
      bill.sequence = Math.round(sequence);
      bill.roomNumber = row[1].trim();
      bill.waterType = row[2].trim();
      bill.startDate = row[3].trim();
      bill.endDate = row[4].trim();
      bill.usage = usage;
      bill.fee = fee;
      bills.push(bill);
    }
    return bills;
  }

  static latestPageBills(raw: string): WaterBill[] {
    const bills = WaterService.parsePage(raw);
    if (bills.length === 0) {
      return [];
    }
    const latest = bills.map((bill: WaterBill): string =>
      WaterService.normalizeDate(bill.endDate) || WaterService.normalizeDate(bill.startDate)).sort().reverse()[0];
    return bills.filter((bill: WaterBill): boolean =>
      (WaterService.normalizeDate(bill.endDate) || WaterService.normalizeDate(bill.startDate)) === latest)
      .sort((left: WaterBill, right: WaterBill): number => {
        const type = Number(left.waterType === '冷水') - Number(right.waterType === '冷水');
        return type !== 0 ? type : left.sequence - right.sequence;
      });
  }

  static mergeBills(bills: WaterBill[]): WaterBill[] {
    const result: WaterBill[] = [];
    const seen: string[] = [];
    for (const bill of bills) {
      const key = `${bill.sequence}|${bill.waterType}|${bill.startDate}|${bill.endDate}`;
      if (seen.indexOf(key) >= 0) {
        continue;
      }
      seen.push(key);
      result.push(bill);
    }
    result.sort((left: WaterBill, right: WaterBill): number => {
      const leftDate = WaterService.normalizeDate(left.endDate) || WaterService.normalizeDate(left.startDate);
      const rightDate = WaterService.normalizeDate(right.endDate) || WaterService.normalizeDate(right.startDate);
      const byEnd = rightDate.localeCompare(leftDate);
      if (byEnd !== 0) {
        return byEnd;
      }
      const byType = Number(left.waterType === '冷水') - Number(right.waterType === '冷水');
      return byType !== 0 ? byType : left.sequence - right.sequence;
    });
    return result;
  }

  static filterLatest(bills: WaterBill[], semesterStart: string): WaterBill[] {
    const start = WaterService.normalizeDate(semesterStart);
    if (start.length === 0) {
      return bills;
    }
    return bills.filter((bill: WaterBill): boolean => {
      const billDate = WaterService.normalizeDate(bill.endDate) || WaterService.normalizeDate(bill.startDate);
      return billDate.length === 0 || billDate >= start;
    });
  }

  static filterHistory(bills: WaterBill[], semesterStart: string): WaterBill[] {
    const start = WaterService.normalizeDate(semesterStart);
    if (start.length === 0) {
      return [];
    }
    return bills.filter((bill: WaterBill): boolean => {
      const billDate = WaterService.normalizeDate(bill.endDate) || WaterService.normalizeDate(bill.startDate);
      return billDate.length > 0 && billDate < start;
    });
  }

  static normalizeDate(value: string): string {
    const trimmed = value.trim();
    if (trimmed.length === 0) {
      return '';
    }
    let year = 0;
    let month = 0;
    let day = 0;
    const sep = /^(\d{4})[-/.年](\d{1,2})[-/.月](\d{1,2})/.exec(trimmed);
    if (sep) {
      year = Number(sep[1]);
      month = Number(sep[2]);
      day = Number(sep[3]);
    } else {
      const compact = /^(\d{4})(\d{2})(\d{2})(?:\D|$)/.exec(trimmed);
      if (!compact) {
        return '';
      }
      year = Number(compact[1]);
      month = Number(compact[2]);
      day = Number(compact[3]);
    }
    const date = new Date(year, month - 1, day);
    if (date.getFullYear() !== year || date.getMonth() !== month - 1 || date.getDate() !== day) {
      return '';
    }
    return `${year}-${`${month}`.padStart(2, '0')}-${`${day}`.padStart(2, '0')}`;
  }
}

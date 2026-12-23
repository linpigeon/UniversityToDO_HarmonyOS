import { WaterBill } from '../model/Utility';

export const DEFAULT_SHARE_COUNT: number = 4;

export class WaterSplitResult {
  current: WaterBill[] = [];
  history: WaterBill[] = [];
}

export class WaterMonthlySummary {
  monthKey: string = '';
  monthLabel: string = '';
  periodText: string = '';
  totalUsage: number = 0;
  totalFee: number = 0;
  perPersonFee: number = 0;
  detailText: string = '';
  bills: WaterBill[] = [];
}

class WaterTypeTotals {
  type: string = '';
  usage: number = 0;
  fee: number = 0;
}

export class WaterService {
  static readonly DEFAULT_SHARE_COUNT: number = DEFAULT_SHARE_COUNT;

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
    document.querySelectorAll('.paginate_button, .pagination a, .pagination button').forEach(function(a){
      const n=parseInt((a.textContent||'').trim(),10);
      if(Number.isFinite(n)){
        if(n>max){max=n;target=a;}
        const p=a.parentElement;
        if(a.classList.contains('current')||a.classList.contains('active')||(p&&p.classList.contains('active'))){
          cur=n;
        }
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
      if(sig===st.beforeSig&&Date.now()-st.clickedAt<6000)return 'waiting';
    }
    return 'ready';
  })()`;

  static readonly readTableScript: string = '(()=>JSON.stringify(Array.from(' +
    "document.querySelectorAll('table tbody tr')" +
    ').map(r=>Array.from(r.cells).map(c=>(c.innerText||"").trim()))))()';

  static readonly readAllDataTablesScript: string = `(()=>{
    const $=window.jQuery||window.$;
    if(!$||!$.fn||!$.fn.dataTable)return '';
    const tables=Array.from(document.querySelectorAll('table'));
    for(const tbl of tables){
      if($.fn.dataTable.isDataTable(tbl)){
        const dt=$(tbl).DataTable();
        if(dt&&typeof dt.rows==='function'){
          const rows=[];
          const nodes=dt.rows().nodes();
          if(nodes&&nodes.length>0){
            Array.from(nodes).forEach(function(r){
              if(r&&r.cells){
                rows.push(Array.from(r.cells).map(function(c){return (c.innerText||'').trim();}));
              }
            });
          }else{
            const data=dt.rows().data();
            if(data&&data.length>0){
              Array.from(data).forEach(function(item){
                if(Array.isArray(item)){
                  rows.push(item.map(function(c){return String(c==null?'':c).replace(/<[^>]*>/g,'').trim();}));
                }
              });
            }
          }
          if(rows.length>0)return JSON.stringify(rows);
        }
      }
    }
    return '';
  })()`;

  static readonly previousPageScript: string = `(()=>{
    const isEnabled=function(el){
      if(!el)return false;
      const p=el.parentElement;
      if(el.disabled)return false;
      if(el.classList.contains('disabled')||(p&&p.classList.contains('disabled')))return false;
      if(el.getAttribute('aria-disabled')==='true')return false;
      return true;
    };
    const all=Array.from(document.querySelectorAll('.paginate_button, .pagination a, .pagination button'));
    let curNum=0;
    for(const el of all){
      const p=el.parentElement;
      if(el.classList.contains('current')||el.classList.contains('active')||(p&&p.classList.contains('active'))){
        const n=parseInt((el.textContent||'').trim(),10);
        if(Number.isFinite(n)){curNum=n;break;}
      }
    }
    if(curNum>1){
      const prevNumBtn=all.find(function(el){
        return (el.textContent||'').trim()===String(curNum-1)&&isEnabled(el);
      });
      if(prevNumBtn){prevNumBtn.click();return 'previous';}
    }
    const prevBtn=Array.from(document.querySelectorAll('.paginate_button.previous, .pagination .prev a, .pagination .prev button')).find(isEnabled);
    if(prevBtn){prevBtn.click();return 'previous';}
    const byText=all.find(function(el){
      const t=(el.textContent||'').trim();
      return (t==='<'||t==='‹'||t==='上一页')&&isEnabled(el);
    });
    if(!byText)return 'done';
    byText.click();
    return 'previous';
  })()`;

  static round2(value: number): number {
    if (!Number.isFinite(value)) {
      return 0;
    }
    const sign = value < 0 ? -1 : 1;
    const rounded = Math.round(Math.abs(value) * 100 + 1e-9) / 100;
    return rounded === 0 ? 0 : sign * rounded;
  }

  static perPersonFee(fee: number, shareCount: number = DEFAULT_SHARE_COUNT): number {
    if (!Number.isFinite(fee) || fee <= 0 || !Number.isFinite(shareCount) || shareCount <= 0) {
      return 0;
    }
    return WaterService.round2(fee / shareCount);
  }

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
      bill.usage = WaterService.round2(usage);
      bill.fee = WaterService.round2(fee);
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

  static splitCurrentAndHistory(bills: WaterBill[], semesterStart: string): WaterSplitResult {
    const merged = WaterService.mergeBills(bills);
    const result = new WaterSplitResult();
    if (merged.length === 0) {
      return result;
    }
    const start = WaterService.normalizeDate(semesterStart);
    if (start.length > 0) {
      for (const bill of merged) {
        const billDate = WaterService.normalizeDate(bill.endDate) || WaterService.normalizeDate(bill.startDate);
        if (billDate.length === 0 || billDate >= start) {
          result.current.push(bill);
        } else {
          result.history.push(bill);
        }
      }
      return result;
    }

    let latestMonth = '';
    for (const bill of merged) {
      const billDate = WaterService.normalizeDate(bill.endDate) || WaterService.normalizeDate(bill.startDate);
      if (billDate.length >= 7) {
        const monthKey = billDate.substring(0, 7);
        if (monthKey > latestMonth) {
          latestMonth = monthKey;
        }
      }
    }
    for (const bill of merged) {
      const billDate = WaterService.normalizeDate(bill.endDate) || WaterService.normalizeDate(bill.startDate);
      const monthKey = billDate.length >= 7 ? billDate.substring(0, 7) : '';
      if (latestMonth.length === 0 || monthKey.length === 0 || monthKey === latestMonth) {
        result.current.push(bill);
      } else {
        result.history.push(bill);
      }
    }
    return result;
  }

  static filterLatest(bills: WaterBill[], semesterStart: string): WaterBill[] {
    return WaterService.splitCurrentAndHistory(bills, semesterStart).current;
  }

  static filterHistory(bills: WaterBill[], semesterStart: string): WaterBill[] {
    return WaterService.splitCurrentAndHistory(bills, semesterStart).history;
  }

  static groupByMonth(bills: WaterBill[], shareCount: number = DEFAULT_SHARE_COUNT): WaterMonthlySummary[] {
    const merged = WaterService.mergeBills(bills);
    const map: Map<string, WaterBill[]> = new Map<string, WaterBill[]>();
    for (const bill of merged) {
      const billDate = WaterService.normalizeDate(bill.endDate) || WaterService.normalizeDate(bill.startDate);
      const monthKey = billDate.length >= 7 ? billDate.substring(0, 7) : 'unknown';
      const bucket = map.get(monthKey);
      if (bucket === undefined) {
        map.set(monthKey, [bill]);
      } else {
        bucket.push(bill);
      }
    }

    const keys: string[] = [];
    map.forEach((_: WaterBill[], key: string): void => {
      keys.push(key);
    });
    keys.sort((left: string, right: string): number => {
      if (left === 'unknown') return 1;
      if (right === 'unknown') return -1;
      return right.localeCompare(left);
    });

    const summaries: WaterMonthlySummary[] = [];
    for (const key of keys) {
      const groupBills = map.get(key) ?? [];
      const summary = new WaterMonthlySummary();
      summary.monthKey = key;
      summary.monthLabel = key.length === 7 && key.charAt(4) === '-'
        ? `${Number(key.substring(0, 4))}年${Number(key.substring(5, 7))}月`
        : '日期未知';
      summary.bills = groupBills;

      let totalUsage = 0;
      let totalFee = 0;
      let minDate = '';
      let maxDate = '';
      const typeOrder: string[] = [];
      const typeTotals: Map<string, WaterTypeTotals> = new Map<string, WaterTypeTotals>();

      for (const bill of groupBills) {
        totalUsage += Number.isFinite(bill.usage) ? bill.usage : 0;
        totalFee += Number.isFinite(bill.fee) ? bill.fee : 0;
        const sDate = WaterService.normalizeDate(bill.startDate) || bill.startDate.trim();
        const eDate = WaterService.normalizeDate(bill.endDate) || bill.endDate.trim();
        if (sDate.length > 0 && (minDate.length === 0 || sDate < minDate)) {
          minDate = sDate;
        }
        if (eDate.length > 0 && (maxDate.length === 0 || eDate > maxDate)) {
          maxDate = eDate;
        }
        const label = bill.waterType.trim().length > 0 ? bill.waterType.trim() : '水费';
        let entry = typeTotals.get(label);
        if (entry === undefined) {
          entry = new WaterTypeTotals();
          entry.type = label;
          typeTotals.set(label, entry);
          typeOrder.push(label);
        }
        entry.usage += Number.isFinite(bill.usage) ? bill.usage : 0;
        entry.fee += Number.isFinite(bill.fee) ? bill.fee : 0;
      }

      summary.totalUsage = WaterService.round2(totalUsage);
      summary.totalFee = WaterService.round2(totalFee);
      summary.perPersonFee = WaterService.perPersonFee(summary.totalFee, shareCount);
      summary.periodText = minDate.length > 0 && maxDate.length > 0
        ? (minDate === maxDate ? minDate : `${minDate} – ${maxDate}`)
        : (maxDate || minDate);

      typeOrder.sort((left: string, right: string): number => {
        const rank = (t: string): number => t.indexOf('冷') >= 0 ? 0 : (t.indexOf('热') >= 0 ? 1 : 2);
        const diff = rank(left) - rank(right);
        return diff !== 0 ? diff : left.localeCompare(right);
      });
      const detailParts: string[] = [];
      for (const label of typeOrder) {
        const entry = typeTotals.get(label)!;
        const roundedUsage = WaterService.round2(entry.usage);
        const roundedFee = WaterService.round2(entry.fee);
        const usageText = `${roundedUsage}`;
        detailParts.push(`${label} ${usageText} m³ (¥${roundedFee.toFixed(2)})`);
      }
      summary.detailText = detailParts.join(' · ');
      summaries.push(summary);
    }
    return summaries;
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

import { AcademicStats, ExamInfo, GradeInfo } from '../model/Academic';
import { extractZhengfangContextPrefix } from './UniversalAcademicParser';

interface AcademicResultShell {
  done?: boolean;
  ok?: boolean;
  message?: string;
  items?: ExamRow[];
  grades?: GradeRow[];
  allGrades?: GradeRow[];
  planItems?: PlanRow[];
  examItems?: ExamInfo[];
  gradeItems?: GradeInfo[];
  allGradeItems?: GradeInfo[];
  minimumGraduationCredits?: number;
  plannedCourseCount?: number;
}

interface AcademicPage {
  items?: ExamRow[];
  grades?: GradeRow[];
  totalPage?: number | string;
}

interface ExamRow {
  xnm?: number | string;
  xqmmc?: number | string;
  kcmc?: string;
  kch?: string;
  ksmc?: string;
  ksfs?: string;
  cdmc?: string;
  cdxqmc?: string;
  xqmc?: string;
  zwh?: string;
  jxbmc?: string;
  kkxy?: string;
  cxbj?: string;
  bz?: string;
  kssj?: string;
}

interface GradeRow {
  xnm?: number | string;
  xqmmc?: number | string;
  kch?: string;
  kcmc?: string;
  kcxzmc?: string;
  xf?: number | string;
  jd?: number | string;
  bfzcj?: number | string;
  cj?: number | string;
  xfjd?: number | string;
  khfsmc?: string;
  ksxz?: string;
  jsxm?: string;
  kkbmmc?: string;
  jg_id?: number | string;
  zyh_id?: number | string;
  njdm_id?: number | string;
  cjsfzf?: string;
}

interface PlanRow {
  jg_id?: number | string;
  njdm?: number | string;
  dlbs?: number | string;
  zyh_id?: number | string;
  zdxf?: number | string;
  kcs?: number | string;
}

export class AcademicService {
  static readonly readResultScript: string = '(()=>{const r=window.__utAcademicResult;' +
    'if(!r||!r.done)return "";window.__utAcademicResult=null;return JSON.stringify(r);})()';

  static semesterCode(semester: number): string {
    if (semester === 1) {
      return '3';
    }
    return semester === 2 ? '12' : '16';
  }

  static examUrl(loginUrl: string): string {
    const origin = AcademicService.origin(loginUrl);
    const prefix = extractZhengfangContextPrefix(loginUrl);
    return `${origin}${prefix}/kwgl/kscx_cxXsksxxIndex.html?gnmkdm=N358105&layout=default`;
  }

  static gradeUrl(loginUrl: string): string {
    const origin = AcademicService.origin(loginUrl);
    const prefix = extractZhengfangContextPrefix(loginUrl);
    return `${origin}${prefix}/cjcx/cjcx_cxDgXscj.html?gnmkdm=N305005&layout=default`;
  }

  static captureFramesScript(): string {
    return `(function(){
      var frames=[];
      function collect(win){
        try{
          var doc=win.document;
          if(!doc||!doc.documentElement)return;
          frames.push('<!-- FRAME: '+win.location.href+' -->\\n'+doc.documentElement.outerHTML);
          for(var i=0;i<win.frames.length;i++){
            collect(win.frames[i]);
          }
        }catch(e){}
      }
      collect(window);
      return JSON.stringify({url:window.location.href,html:frames.join('\\n<!--__UTODO_FRAME__-->\\n')});
    })()`;
  }

  static buildExamScript(year: number, semester: number, expectedOrigin: string = ''): string {
    const originGuard = expectedOrigin.trim().length > 0
      ? JSON.stringify(AcademicService.origin(expectedOrigin).toLowerCase())
      : '""';
    const contextPrefix = JSON.stringify(extractZhengfangContextPrefix(expectedOrigin));
    return `(()=>{
      const expectedOrigin=${originGuard};
      const ctxPrefix=${contextPrefix};
      const allowHttp=expectedOrigin.startsWith('http://');
      if(expectedOrigin&&((!allowHttp&&location.protocol!=='https:')||location.origin!==expectedOrigin)){
        window.__utAcademicResult={done:true,ok:false,message:'当前页面不在已配置的教务系统 HTTPS 域名下，已阻止读取',items:[],grades:[],allGrades:[],planItems:[]};
        return 'blocked';
      }
      if(!window.__utAcademicRunning){
        window.__utAcademicRunning=true;
        window.__utAcademicResult={done:false,ok:false,message:'',items:[]};
        async function readTerm(xnm,xqm){
          let page=1,total=1,items=[];
          while(page<=total&&page<=100){
            const p=new URLSearchParams();
            p.set('xnm',xnm);p.set('xqm',xqm);
            p.set('ksmcdmb_id','');p.set('kch','');p.set('kc','');p.set('ksrq','');p.set('kkbm_id','');
            p.set('_search','false');p.set('nd',String(Date.now()));
            p.set('queryModel.showCount','100');p.set('queryModel.currentPage',String(page));
            p.set('queryModel.sortName',' ');p.set('queryModel.sortOrder','asc');p.set('time',String(page));
            const r=await fetch(ctxPrefix+'/kwgl/kscx_cxXsksxxIndex.html?doType=query&gnmkdm=N358105',{
              method:'POST',credentials:'same-origin',
              headers:{'Content-Type':'application/x-www-form-urlencoded;charset=UTF-8','X-Requested-With':'XMLHttpRequest'},
              body:p.toString()
            });
            if(!r.ok)throw new Error('HTTP '+r.status);
            const data=await r.json();
            items=items.concat(Array.isArray(data.items)?data.items:[]);
            total=Number(data.totalPage||1);
            page++;
          }
          return items;
        }
        (async()=>{
          const years=Array.from(document.querySelectorAll('select[name="xnm"] option, #xnm option'))
            .map(function(option){return option.value.trim();})
            .filter(function(value){return /^\\d{4}$/.test(value);});
          if(years.length===0)years.push('${year}');
          let items=[];
          for(const xnm of years){
            for(const xqm of ['3','12','16']){
              const termItems=await readTerm(xnm,xqm);
              items=items.concat(termItems);
            }
          }
          window.__utAcademicResult={done:true,ok:true,message:'',items:items};
        })().catch(e=>{window.__utAcademicResult={done:true,ok:false,message:String(e),items:[]};})
        .finally(()=>{window.__utAcademicRunning=false;});
      }
      return 'started';
    })()`;
  }

  static buildGradeScript(year: number, semester: number, expectedOrigin: string = ''): string {
    const originGuard = expectedOrigin.trim().length > 0
      ? JSON.stringify(AcademicService.origin(expectedOrigin).toLowerCase())
      : '""';
    const contextPrefix = JSON.stringify(extractZhengfangContextPrefix(expectedOrigin));
    return `(()=>{
      const expectedOrigin=${originGuard};
      const ctxPrefix=${contextPrefix};
      const allowHttp=expectedOrigin.startsWith('http://');
      if(expectedOrigin&&((!allowHttp&&location.protocol!=='https:')||location.origin!==expectedOrigin)){
        window.__utAcademicResult={done:true,ok:false,message:'当前页面不在已配置的教务系统 HTTPS 域名下，已阻止读取',items:[],grades:[],allGrades:[],planItems:[]};
        return 'blocked';
      }
      if(!window.__utAcademicRunning){
        window.__utAcademicRunning=true;
        window.__utAcademicResult={done:false,ok:false,message:'',grades:[],allGrades:[],planItems:[]};
        async function readGrades(xnm,xqm){
          let page=1,total=1,items=[];
          while(page<=total&&page<=100){
            const p=new URLSearchParams();
            p.set('xnm',xnm);p.set('xqm',xqm);p.set('sfzgcj','');p.set('kcbj','');p.set('pkey','');
            p.set('_search','false');p.set('nd',String(Date.now()));
            p.set('queryModel.showCount','100');p.set('queryModel.currentPage',String(page));
            p.set('queryModel.sortName',' ');p.set('queryModel.sortOrder','asc');p.set('time',String(page));
            const r=await fetch(ctxPrefix+'/cjcx/cjcx_cxXsgrcj.html?doType=query&gnmkdm=N305005',{
              method:'POST',credentials:'same-origin',
              headers:{'Content-Type':'application/x-www-form-urlencoded;charset=UTF-8','X-Requested-With':'XMLHttpRequest'},
              body:p.toString()
            });
            if(!r.ok)throw new Error('HTTP '+r.status);
            const data=await r.json();
            items=items.concat(Array.isArray(data.items)?data.items:[]);
            total=Number(data.totalPage||1);
            page++;
          }
          return items;
        }
        async function readPlan(student){
          const p=new URLSearchParams();
          p.set('jg_id',student.jg_id||'');p.set('njdm_id',student.njdm_id||'');
          p.set('dlbs','');p.set('zyh_id',student.zyh_id||'');p.set('currentPage_cx','');
          p.set('_search','false');p.set('nd',String(Date.now()));
          p.set('queryModel.showCount','100');p.set('queryModel.currentPage','1');
          p.set('queryModel.sortName',' ');p.set('queryModel.sortOrder','asc');p.set('time','1');
          const r=await fetch(ctxPrefix+'/jxzxjhgl/jxzxjhck_cxJxzxjhckIndex.html?doType=query',{
            method:'POST',credentials:'same-origin',
            headers:{'Content-Type':'application/x-www-form-urlencoded;charset=UTF-8','X-Requested-With':'XMLHttpRequest'},
            body:p.toString()
          });
          if(!r.ok)throw new Error('HTTP '+r.status);
          const data=await r.json();
          if(!Array.isArray(data.items))throw new Error('执行计划返回格式无法识别');
          return data.items;
        }
        (async()=>{
          const allGrades=await readGrades('','');
          const grades=allGrades;
          const student=allGrades.find(function(row){return row.zyh_id;});
          if(!student)throw new Error('无法从成绩中确定专业执行计划筛选条件');
          const planItems=await readPlan(student);
          window.__utAcademicResult={done:true,ok:true,message:'',grades:grades,allGrades:allGrades,planItems:planItems};
        })().catch(e=>{window.__utAcademicResult={done:true,ok:false,message:String(e),grades:[],allGrades:[],planItems:[]};})
        .finally(()=>{window.__utAcademicRunning=false;});
      }
      return 'started';
    })()`;
  }

  static parseExamResult(raw: string, year: number, semester: number): AcademicResultShell {
    try {
      const result = JSON.parse(AcademicService.normalizeJson(raw)) as AcademicResultShell;
      const mapped = (result.items ?? []).map((row: ExamRow): ExamInfo => {
        const exam = new ExamInfo();
        exam.academicYear = AcademicService.number(row.xnm, year);
        exam.semester = AcademicService.number(row.xqmmc, semester);
        exam.courseName = AcademicService.text(row.kcmc);
        exam.courseCode = AcademicService.text(row.kch);
        exam.examName = AcademicService.text(row.ksmc);
        exam.examMethod = AcademicService.text(row.ksfs);
        exam.location = AcademicService.text(row.cdmc);
        exam.campus = AcademicService.text(row.cdxqmc).length > 0
          ? AcademicService.text(row.cdxqmc) : AcademicService.text(row.xqmc);
        exam.seatNumber = AcademicService.text(row.zwh);
        exam.teachingClass = AcademicService.text(row.jxbmc);
        exam.college = AcademicService.text(row.kkxy);
        exam.retakeFlag = AcademicService.text(row.cxbj);
        exam.remark = AcademicService.text(row.bz);
        const times = AcademicService.parseExamTime(AcademicService.text(row.kssj));
        exam.startAt = times[0];
        exam.endAt = times[1];
        return exam;
      }).filter((exam: ExamInfo): boolean => exam.courseName.length > 0 && exam.endAt > exam.startAt);
      const items: ExamInfo[] = [];
      const seen: string[] = [];
      for (const exam of mapped) {
        const key = `${exam.courseCode}|${exam.examName}|${exam.startAt}|${exam.location}|${exam.seatNumber}`;
        if (seen.indexOf(key) < 0) {
          seen.push(key);
          items.push(exam);
        }
      }
      result.examItems = items;
      return result;
    } catch (error) {
      return {
        done: true, ok: false,
        message: `考试接口返回格式无法识别（${error instanceof Error ? error.message : '未知解析错误'}）`, items: []
      } as AcademicResultShell;
    }
  }

  static parseGradeResult(raw: string, year: number, semester: number): AcademicResultShell {
    try {
      const result = JSON.parse(AcademicService.normalizeJson(raw)) as AcademicResultShell;
      result.gradeItems = (result.grades ?? []).map((row: GradeRow): GradeInfo =>
        AcademicService.gradeFrom(row, year, semester))
        .filter((grade: GradeInfo): boolean => grade.courseName.length > 0);
      result.allGradeItems = (result.allGrades ?? []).map((row: GradeRow): GradeInfo =>
        AcademicService.gradeFrom(row, 0, 0))
        .filter((grade: GradeInfo): boolean => grade.courseName.length > 0);
      if (result.ok === false) {
        return result;
      }
      const student = result.allGradeItems.find((grade: GradeInfo): boolean => grade.majorId.length > 0);
      if (!student) {
        result.ok = false;
        result.message = '无法确定专业执行计划筛选条件';
        return result;
      }
      const matches = (result.planItems ?? []).filter((row: PlanRow): boolean =>
        (student.collegeId.length === 0 || AcademicService.text(row.jg_id) === student.collegeId) &&
        (student.admissionYear.length === 0 || AcademicService.text(row.njdm) === student.admissionYear) &&
        AcademicService.text(row.zyh_id) === student.majorId);
      if (matches.length !== 1) {
        result.ok = false;
        result.message = matches.length === 0 ? '未找到与当前专业、年级匹配的执行计划' : '执行计划不唯一，请选定本专业后重试';
        return result;
      }
      result.minimumGraduationCredits = AcademicService.number(matches[0].zdxf, 0);
      result.plannedCourseCount = Math.round(AcademicService.number(matches[0].kcs, 0));
      return result;
    } catch (_) {
      return {
        done: true, ok: false, message: '成绩接口返回格式无法识别', grades: [], allGrades: []
      } as AcademicResultShell;
    }
  }

  static computeStats(grades: GradeInfo[]): AcademicStats {
    const valid = grades.filter((item: GradeInfo): boolean => !item.isVoid);
    let earned = 0;
    let creditTotal = 0;
    let pointTotal = 0;
    let scoreTotal = 0;
    let scoreCount = 0;
    for (const item of valid) {
      if (item.gradePoint > 0) {
        earned += item.credits;
      }
      if (item.credits > 0) {
        creditTotal += item.credits;
      }
      pointTotal += item.creditPoint;
      if (item.hasPercentScore) {
        scoreTotal += item.percentScore;
        scoreCount++;
      }
    }
    const stats = new AcademicStats();
    stats.earnedCredits = Math.round(earned * 100) / 100;
    stats.weightedGradePoint = creditTotal > 0 ? Math.round(pointTotal / creditTotal * 100) / 100 : 0;
    stats.averageScore = scoreCount > 0 ? Math.round(scoreTotal / scoreCount * 100) / 100 : 0;
    return stats;
  }

  private static gradeFrom(row: GradeRow, year: number, semester: number): GradeInfo {
    const grade = new GradeInfo();
    grade.academicYear = AcademicService.number(row.xnm, year);
    grade.semester = AcademicService.number(row.xqmmc, semester);
    grade.courseCode = AcademicService.text(row.kch);
    grade.courseName = AcademicService.text(row.kcmc);
    grade.courseNature = AcademicService.text(row.kcxzmc);
    grade.credits = AcademicService.number(row.xf, 0);
    grade.gradeText = AcademicService.text(row.cj);
    const percent = AcademicService.optionalNumber(row.bfzcj) ?? AcademicService.optionalNumber(row.cj);
    grade.hasPercentScore = percent !== null;
    grade.percentScore = percent ?? 0;
    grade.gradePoint = AcademicService.number(row.jd, 0);
    grade.creditPoint = AcademicService.number(row.xfjd, grade.credits * grade.gradePoint);
    grade.assessment = AcademicService.text(row.khfsmc);
    grade.examNature = AcademicService.text(row.ksxz);
    grade.teacher = AcademicService.text(row.jsxm);
    grade.college = AcademicService.text(row.kkbmmc);
    grade.collegeId = AcademicService.text(row.jg_id);
    grade.majorId = AcademicService.text(row.zyh_id);
    grade.admissionYear = AcademicService.text(row.njdm_id);
    grade.isVoid = AcademicService.text(row.cjsfzf) === '是';
    return grade;
  }

  private static parseExamTime(raw: string): number[] {
    const match = /^(\d{4}-\d{2}-\d{2})\((\d{2}:\d{2})-(\d{2}:\d{2})\)$/.exec(raw.trim());
    if (match === null) {
      return [0, 0];
    }
    const start = new Date(`${match[1]}T${match[2]}:00`).getTime();
    const end = new Date(`${match[1]}T${match[3]}:00`).getTime();
    return start < end ? [start, end] : [0, 0];
  }

  private static normalizeJson(raw: string): string {
    const trimmed = raw.trim();
    if (trimmed.startsWith('"')) {
      try {
        return JSON.parse(trimmed) as string;
      } catch (_) {
        return trimmed;
      }
    }
    return trimmed;
  }

  private static origin(url: string): string {
    const match = /^https?:\/\/[^/]+/i.exec(url.trim());
    return match === null ? '' : match[0];
  }

  private static text(value: string | number | undefined): string {
    if (typeof value === 'string') {
      return value.trim();
    }
    return typeof value === 'number' ? `${value}` : '';
  }

  private static number(value: number | string | undefined, fallback: number): number {
    const parsed = AcademicService.optionalNumber(value);
    return parsed === null ? fallback : parsed;
  }

  private static optionalNumber(value: number | string | undefined): number | null {
    if (typeof value === 'number') {
      return Number.isFinite(value) ? value : null;
    }
    if (typeof value === 'string' && value.trim().length > 0) {
      const parsed = Number(value);
      return Number.isFinite(parsed) ? parsed : null;
    }
    return null;
  }
}

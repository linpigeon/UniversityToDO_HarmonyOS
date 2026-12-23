export class ExamInfo {
  id: string = '';
  academicYear: number = 0;
  semester: number = 0;
  courseName: string = '';
  courseCode: string = '';
  examName: string = '';
  examMethod: string = '';
  location: string = '';
  campus: string = '';
  seatNumber: string = '';
  teachingClass: string = '';
  college: string = '';
  retakeFlag: string = '';
  remark: string = '';
  startAt: number = 0;
  endAt: number = 0;
  isManual: boolean = false;
}

export class ExamCacheFile {
  schemaVersion: number = 1;
  items: ExamInfo[] = [];
  lastAcademicYear: number = 0;
  lastSemester: number = 0;
  syncedAt: number = 0;

  static from(value: ExamCacheFile): ExamCacheFile {
    const file = new ExamCacheFile();
    file.schemaVersion = value.schemaVersion ?? 1;
    file.items = (value.items ?? []).map((item: ExamInfo): ExamInfo => {
      const exam = new ExamInfo();
      exam.id = item.id ?? '';
      exam.academicYear = item.academicYear ?? 0;
      exam.semester = item.semester ?? 0;
      exam.courseName = item.courseName ?? '';
      exam.courseCode = item.courseCode ?? '';
      exam.examName = item.examName ?? '';
      exam.examMethod = item.examMethod ?? '';
      exam.location = item.location ?? '';
      exam.campus = item.campus ?? '';
      exam.seatNumber = item.seatNumber ?? '';
      exam.teachingClass = item.teachingClass ?? '';
      exam.college = item.college ?? '';
      exam.retakeFlag = item.retakeFlag ?? '';
      exam.remark = item.remark ?? '';
      exam.startAt = item.startAt ?? 0;
      exam.endAt = item.endAt ?? 0;
      exam.isManual = item.isManual ?? false;
      return exam;
    });
    file.lastAcademicYear = value.lastAcademicYear ?? 0;
    file.lastSemester = value.lastSemester ?? 0;
    file.syncedAt = value.syncedAt ?? 0;
    return file;
  }
}

export class GradeInfo {
  academicYear: number = 0;
  semester: number = 0;
  courseCode: string = '';
  courseName: string = '';
  courseNature: string = '';
  credits: number = 0;
  gradeText: string = '';
  percentScore: number = 0;
  hasPercentScore: boolean = false;
  gradePoint: number = 0;
  creditPoint: number = 0;
  assessment: string = '';
  examNature: string = '';
  teacher: string = '';
  college: string = '';
  collegeId: string = '';
  majorId: string = '';
  admissionYear: string = '';
  isVoid: boolean = false;
}

export class AcademicStats {
  minimumGraduationCredits: number = 0;
  plannedCourseCount: number = 0;
  earnedCredits: number = 0;
  weightedGradePoint: number = 0;
  averageScore: number = 0;
}

export class GradeCacheFile {
  schemaVersion: number = 1;
  grades: GradeInfo[] = [];
  stats: AcademicStats = new AcademicStats();
  lastAcademicYear: number = 0;
  lastSemester: number = 0;
  syncedAt: number = 0;

  static from(value: GradeCacheFile): GradeCacheFile {
    const file = new GradeCacheFile();
    file.schemaVersion = value.schemaVersion ?? 1;
    file.grades = (value.grades ?? []).map((item: GradeInfo): GradeInfo => {
      const grade = new GradeInfo();
      grade.academicYear = item.academicYear ?? 0;
      grade.semester = item.semester ?? 0;
      grade.courseCode = item.courseCode ?? '';
      grade.courseName = item.courseName ?? '';
      grade.courseNature = item.courseNature ?? '';
      grade.credits = item.credits ?? 0;
      grade.gradeText = item.gradeText ?? '';
      grade.percentScore = item.percentScore ?? 0;
      grade.hasPercentScore = item.hasPercentScore ?? false;
      grade.gradePoint = item.gradePoint ?? 0;
      grade.creditPoint = item.creditPoint ?? 0;
      grade.assessment = item.assessment ?? '';
      grade.examNature = item.examNature ?? '';
      grade.teacher = item.teacher ?? '';
      grade.college = item.college ?? '';
      grade.collegeId = item.collegeId ?? '';
      grade.majorId = item.majorId ?? '';
      grade.admissionYear = item.admissionYear ?? '';
      grade.isVoid = item.isVoid ?? false;
      return grade;
    });
    const rawStats = value.stats ?? new AcademicStats();
    const stats = new AcademicStats();
    stats.minimumGraduationCredits = rawStats.minimumGraduationCredits ?? 0;
    stats.plannedCourseCount = rawStats.plannedCourseCount ?? 0;
    stats.earnedCredits = rawStats.earnedCredits ?? 0;
    stats.weightedGradePoint = rawStats.weightedGradePoint ?? 0;
    stats.averageScore = rawStats.averageScore ?? 0;
    file.stats = stats;
    file.lastAcademicYear = value.lastAcademicYear ?? 0;
    file.lastSemester = value.lastSemester ?? 0;
    file.syncedAt = value.syncedAt ?? 0;
    return file;
  }
}

export class ExamFetchResult {
  success: boolean = false;
  message: string = '';
  items: ExamInfo[] = [];

  static from(success: boolean, message: string, items: ExamInfo[]): ExamFetchResult {
    const result = new ExamFetchResult();
    result.success = success;
    result.message = message;
    result.items = items;
    return result;
  }
}

export class GradeFetchResult {
  success: boolean = false;
  message: string = '';
  grades: GradeInfo[] = [];
  stats: AcademicStats = new AcademicStats();

  static from(success: boolean, message: string, grades: GradeInfo[], stats: AcademicStats): GradeFetchResult {
    const result = new GradeFetchResult();
    result.success = success;
    result.message = message;
    result.grades = grades;
    result.stats = stats;
    return result;
  }
}

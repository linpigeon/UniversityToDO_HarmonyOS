require('../tools/test-runtime.cjs');
const assert = require('assert');
const { ExamCacheFile, GradeCacheFile } = require('../entry/src/main/ets/model/Academic.ets');
const exams = ExamCacheFile.from({
  items: [
    { academicYear: 2025, semester: 1, courseName: '上学期', startAt: 1, endAt: 2 },
    { academicYear: 2025, semester: 2, courseName: '下学期', startAt: 3, endAt: 4 }
  ],
  lastAcademicYear: 2025,
  lastSemester: 2
});
assert.strictEqual(exams.items.length, 2);
assert.strictEqual(exams.items[1].startAt, 3);
assert.strictEqual(exams.items[1].semester, 2);
const grades = GradeCacheFile.from({
  grades: [
    { academicYear: 2025, semester: 1, courseName: 'A', credits: 3 },
    { academicYear: 2025, semester: 2, courseName: 'B', credits: 2 }
  ],
  stats: { minimumGraduationCredits: 165, plannedCourseCount: 91, earnedCredits: 100, weightedGradePoint: 3.2, averageScore: 85 }
});
assert.strictEqual(grades.grades.length, 2);
assert.strictEqual(grades.stats.minimumGraduationCredits, 165);
assert.strictEqual(grades.stats.plannedCourseCount, 91);
console.log('全学期考试、成绩与专业计划缓存模型测试通过');

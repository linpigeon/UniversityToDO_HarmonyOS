export class CourseTaskPoint {
  title: string = '';
  count: number = 0;
}

export class CourseSummary {
  courseId: number = 0;
  clazzId: number = 0;
  personId: number = 0;
  name: string = '';
  className: string = '';
  pendingCount: number = 0;
  taskPoints: CourseTaskPoint[] = [];
}

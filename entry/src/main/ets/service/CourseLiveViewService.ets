import { liveViewManager } from '@kit.LiveViewKit';
import { wantAgent } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { CourseTimeline } from './CourseTimeline';

export class CourseLiveViewService {
  private static readonly VIEW_ID: number = 20261125;
  private static readonly BRAND_COLOR: string = '#FF317AF7';
  private active: boolean = false;
  private key: string = '';
  private phase: string = '';
  private cleaned: boolean = false;
  private sequence: number = 0;
  private stoppedAfterKey: string = '';

  async synchronize(timeline: CourseTimeline | null, probe: boolean = false): Promise<string> {
    try {
      if (!probe && !await liveViewManager.isLiveViewEnabled()) {
        this.active = false;
        this.key = '';
        this.phase = '';
        return '实况窗未开启，请在系统设置中允许 UniversityToDo 显示实况窗';
      }
      if (timeline === null) {
        if (!this.cleaned) {
          await this.stop(null);
        }
        return '';
      }
      if (timeline.phase === 'after') {
        if (!this.active && this.stoppedAfterKey === timeline.key) {
          return '';
        }
        if (this.active) {
          await this.stop(timeline);
        } else {
          this.cleaned = true;
        }
        this.stoppedAfterKey = timeline.key;
        return '';
      }
      const shouldAlert = !probe &&
        timeline.phase === 'current' &&
        (!this.active || this.key !== timeline.key || this.phase !== 'current');
      const view = await this.buildView(timeline, !shouldAlert);
      if (this.active) {
        try {
          await liveViewManager.updateLiveView(view);
        } catch (error) {
          const code = (error as BusinessError).code;
          if (code !== 1003500009 && code !== 1003500010) {
            throw error as Error;
          }
          this.active = false;
          await liveViewManager.startLiveView(view);
        }
      } else {
        try {
          await liveViewManager.startLiveView(view);
        } catch (error) {
          if ((error as BusinessError).code !== 1003500006) throw error as Error;
          await liveViewManager.updateLiveView(view);
        }
      }
      this.active = true;
      this.key = timeline.key;
      this.phase = timeline.phase;
      this.cleaned = false;
      this.stoppedAfterKey = '';
      return '';
    } catch (error) {
      return this.formatError(error);
    }
  }

  async forceStop(): Promise<string> {
    try {
      this.stoppedAfterKey = '';
      await this.stop(null);
      return '';
    } catch (error) {
      return this.formatError(error);
    }
  }

  private formatError(error: Object): string {
    const code = (error as BusinessError).code;
    if (code === 1003500004) {
      return '系统实况窗开关未开启（1003500004），请在系统设置中允许 UniversityToDo 显示实况窗';
    }
    if (code === 1003500005) {
      return '实况窗权益未生效（1003500005），请检查 AGC 场景权益和签名 Profile';
    }
    const message = (error as BusinessError).message ?? '未知错误';
    return `课程实况窗更新失败（${typeof code === 'number' ? code : '未知'}）：${message}`;
  }

  private async buildView(timeline: CourseTimeline, isMute: boolean): Promise<liveViewManager.LiveView> {
    let layoutData: liveViewManager.FlightLayout | liveViewManager.ProgressLayout;
    if (timeline.phase === 'upcoming') {
      const flightLayout: liveViewManager.FlightLayout = {
        layoutType: liveViewManager.LayoutType.LAYOUT_TYPE_FLIGHT,
        firstTitle: timeline.startLabel || timeline.session.startTime || '--:--',
        firstContent: '开始上课',
        lastTitle: timeline.endLabel || timeline.session.endTime || '--:--',
        lastContent: '预计下课',
        style: liveViewManager.FlightLayoutStyle.STYLE_FLIGHT_EMPHASIS,
        spaceType: liveViewManager.SpaceType.SPACE_TYPE_TEXT,
        spaceText: timeline.spaceText || '即将上课',
        isHorizontalLineDisplayed: true
      };
      if (timeline.teacherText.length > 0) {
        flightLayout.additionalText = timeline.teacherText;
      }
      layoutData = flightLayout;
    } else if (timeline.phase === 'current') {
      layoutData = {
        layoutType: liveViewManager.LayoutType.LAYOUT_TYPE_PROGRESS,
        progress: Math.round(timeline.progress),
        color: CourseLiveViewService.BRAND_COLOR,
        lineType: liveViewManager.LineType.LINE_TYPE_NORMAL_SOLID_LINE,
        indicatorType: liveViewManager.IndicatorType.INDICATOR_TYPE_OVERLAY,
        indicatorIcon: 'course_indicator.png',
        nodeIcons: ['course_start.png', 'course_end.png']
      };
    } else {
      layoutData = {
        layoutType: liveViewManager.LayoutType.LAYOUT_TYPE_PROGRESS,
        progress: 100,
        color: CourseLiveViewService.BRAND_COLOR,
        lineType: liveViewManager.LineType.LINE_TYPE_NORMAL_SOLID_LINE,
        indicatorType: liveViewManager.IndicatorType.INDICATOR_TYPE_UNDISPLAYED,
        nodeIcons: ['course_start.png', 'course_end.png']
      };
    }

    const primary: liveViewManager.PrimaryData = {
      title: timeline.title,
      content: [{ text: timeline.contentText.length > 0 ? timeline.contentText : timeline.detail }],
      keepTime: timeline.phase === 'after' ? timeline.keepSeconds : 0,
      aliveTime: timeline.aliveSeconds,
      clickAction: await wantAgent.getWantAgent({
        wants: [{
          bundleName: 'com.CompanyName.UniversityTodos',
          abilityName: 'EntryAbility',
          parameters: { target: 'timetable' }
        }],
        actionType: wantAgent.OperationType.START_ABILITIES,
        requestCode: 0,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      }),
      layoutData
    };

    const data: liveViewManager.LiveViewData = { primary };
    if (timeline.phase === 'after' || timeline.phase === 'stopped') {
      data.capsule = {
        type: liveViewManager.CapsuleType.CAPSULE_TYPE_TEXT,
        status: -1,
        icon: 'course_capsule.png',
        title: timeline.capsuleTitle || '已下课',
        content: timeline.capsuleContent || '课程结束',
        backgroundColor: CourseLiveViewService.BRAND_COLOR
      };
    } else {
      data.capsule = {
        type: liveViewManager.CapsuleType.CAPSULE_TYPE_TIMER,
        status: 1,
        icon: 'course_capsule.png',
        content: timeline.capsuleContent || (timeline.phase === 'current' ? '上课中' : '即将上课'),
        time: timeline.timerMs,
        isCountdown: timeline.countdown,
        isPaused: false,
        backgroundColor: CourseLiveViewService.BRAND_COLOR
      };
    }

    const view: liveViewManager.LiveView = {
      id: CourseLiveViewService.VIEW_ID,
      sequence: this.nextSequence(),
      event: 'SCHEDULE',
      isMute,
      lifeCycleMode: liveViewManager.LifeCycleMode.STOP_BY_APP,
      liveViewData: data
    };
    if (timeline.phase === 'upcoming' || timeline.phase === 'current') {
      view.timer = {
        time: timeline.timerMs,
        isCountdown: timeline.countdown,
        isPaused: false
      };
    }
    return view;
  }

  private nextSequence(): number {
    this.sequence = Math.max(this.sequence + 1, Math.floor(Date.now() / 1000));
    return this.sequence;
  }

  private async stop(timeline: CourseTimeline | null): Promise<void> {
    const closing = timeline ?? new CourseTimeline();
    if (timeline === null) {
      closing.phase = 'stopped';
      closing.title = '课程已结束';
      closing.detail = '今日课程状态已更新';
      closing.contentText = '今日课程状态已更新';
      closing.capsuleTitle = '已结束';
      closing.capsuleContent = '已结束';
      closing.progress = 100;
      closing.keepSeconds = 0;
      closing.aliveSeconds = 15;
    }
    try {
      await liveViewManager.stopLiveView(await this.buildView(closing, true));
    } catch (error) {
      const code = (error as BusinessError).code;
      if (code !== 1003500009 && code !== 1003500010) throw error as Error;
    }
    this.active = false;
    this.key = '';
    this.phase = '';
    this.cleaned = true;
  }
}

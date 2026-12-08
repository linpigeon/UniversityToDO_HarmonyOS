import { liveViewManager } from '@kit.LiveViewKit';
import { wantAgent } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { CourseTimeline } from './CourseTimeline';

export class CourseLiveViewService {
  private static readonly VIEW_ID: number = 20261125;
  private active: boolean = false;
  private key: string = '';
  private cleaned: boolean = false;
  private sequence: number = 0;
  private stoppedAfterKey: string = '';

  async synchronize(timeline: CourseTimeline | null, probe: boolean = false): Promise<string> {
    try {
      if (!probe && !await liveViewManager.isLiveViewEnabled()) {
        this.active = false;
        this.key = '';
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
      const view = await this.buildView(timeline);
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
      this.cleaned = false;
      this.stoppedAfterKey = '';
      return '';
    } catch (error) {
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
  }

  private async buildView(timeline: CourseTimeline): Promise<liveViewManager.LiveView> {
    const primary: liveViewManager.PrimaryData = {
      title: timeline.title,
      content: [{ text: timeline.detail }],
      keepTime: timeline.phase === 'after' ? 600 : 0,
      aliveTime: timeline.aliveSeconds,
      clickAction: await wantAgent.getWantAgent({
        wants: [{
          bundleName: 'com.example.universityreminder.merged',
          abilityName: 'EntryAbility',
          parameters: { target: 'timetable' }
        }],
        actionType: wantAgent.OperationType.START_ABILITIES,
        requestCode: 0,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      }),
      layoutData: {
        layoutType: liveViewManager.LayoutType.LAYOUT_TYPE_PROGRESS,
        progress: Math.round(timeline.progress),
        color: '#FF317AF7',
        nodeIcons: ['course_start.png', 'course_end.png']
      }
    };
    const data: liveViewManager.LiveViewData = { primary };
    if (timeline.phase === 'after') {
      data.capsule = {
        type: liveViewManager.CapsuleType.CAPSULE_TYPE_TEXT,
        status: 1,
        icon: 'course_start.png',
        title: '已下课',
        content: timeline.capsuleContent,
        backgroundColor: '#FF308977'
      };
    } else {
      data.capsule = {
        type: liveViewManager.CapsuleType.CAPSULE_TYPE_TIMER,
        status: 1,
        icon: 'course_start.png',
        content: timeline.capsuleContent,
        time: timeline.timerMs,
        isCountdown: timeline.countdown,
        isPaused: false,
        backgroundColor: timeline.phase === 'current' ? '#FF308977' : '#FF317AF7'
      };
    }
    return {
      id: CourseLiveViewService.VIEW_ID,
      sequence: this.nextSequence(),
      event: 'SCHEDULE',
      isMute: timeline.phase !== 'current',
      lifeCycleMode: liveViewManager.LifeCycleMode.STOP_BY_APP,
      liveViewData: data
    };
  }

  private nextSequence(): number {
    this.sequence = Math.max(this.sequence + 1, Math.floor(Date.now() / 1000));
    return this.sequence;
  }

  private async stop(timeline: CourseTimeline | null): Promise<void> {
    const closing = timeline ?? new CourseTimeline();
    if (timeline === null) {
      closing.phase = 'after';
      closing.title = '课程已结束';
      closing.detail = '今日课程状态已更新';
    }
    try {
      await liveViewManager.stopLiveView(await this.buildView(closing));
    } catch (error) {
      const code = (error as BusinessError).code;
      if (code !== 1003500009 && code !== 1003500010) throw error as Error;
    }
    this.active = false;
    this.key = '';
    this.cleaned = true;
  }
}

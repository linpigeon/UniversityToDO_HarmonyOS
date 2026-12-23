import { liveViewManager } from '@kit.LiveViewKit';
import { wantAgent } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { CourseTimeline } from './CourseTimeline';

export class CourseLiveViewService {
  private static readonly VIEW_ID: number = 20261125;
  private static readonly INVALID_SEQUENCE: number = 4294967295;
  private active: boolean = false;
  private key: string = '';
  private phase: string = '';
  private cleaned: boolean = false;
  private sequence: number = 0;
  private stoppedAfterKey: string = '';
  private hydrated: boolean = false;
  private lastFingerprint: string = '';

  async synchronize(timeline: CourseTimeline | null, probe: boolean = false): Promise<string> {
    try {
      if (!probe && !await liveViewManager.isLiveViewEnabled()) {
        this.active = false;
        this.key = '';
        this.phase = '';
        this.lastFingerprint = '';
        return '实况窗未开启，请在系统设置中允许 UniversityToDo 显示实况窗';
      }
      await this.hydrateActiveState();
      if (timeline === null) {
        if (!this.cleaned || this.active) {
          await this.stop(null);
        }
        this.lastFingerprint = '';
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
        this.lastFingerprint = '';
        return '';
      }
      const fingerprint = `${timeline.key}|${timeline.phase}|${Math.floor(timeline.progress / 2)}|${timeline.extensionText}`;
      if (!probe && this.active && fingerprint === this.lastFingerprint) {
        return '';
      }
      const shouldAlert = !probe &&
        timeline.phase === 'current' &&
        (!this.active || this.key !== timeline.key || this.phase !== 'current');
      await this.pushActiveView(timeline, !shouldAlert);
      this.active = true;
      this.key = timeline.key;
      this.phase = timeline.phase;
      this.cleaned = false;
      this.stoppedAfterKey = '';
      this.lastFingerprint = fingerprint;
      return '';
    } catch (error) {
      return this.formatError(error);
    }
  }

  async forceStop(): Promise<string> {
    try {
      this.stoppedAfterKey = '';
      this.lastFingerprint = '';
      await this.hydrateActiveState();
      await this.stop(null);
      return '';
    } catch (error) {
      return this.formatError(error);
    }
  }

  private async hydrateActiveState(): Promise<void> {
    if (this.hydrated) {
      return;
    }
    this.hydrated = true;
    await this.syncFromSystemActiveView();
  }

  private async syncFromSystemActiveView(): Promise<boolean> {
    if (typeof liveViewManager.getActiveLiveView !== 'function') {
      return false;
    }
    try {
      const existing = await liveViewManager.getActiveLiveView(CourseLiveViewService.VIEW_ID);
      if (existing) {
        this.active = true;
        if (typeof existing.sequence === 'number' &&
          existing.sequence >= 0 &&
          existing.sequence < CourseLiveViewService.INVALID_SEQUENCE) {
          this.sequence = Math.max(this.sequence, existing.sequence);
        }
        return true;
      }
    } catch (_) {
    }
    return false;
  }

  private async bumpSequenceFromActive(): Promise<void> {
    const prev = this.sequence;
    await this.syncFromSystemActiveView();
    if (this.sequence <= prev) {
      this.sequence = prev + 1;
    }
  }

  private async pushActiveView(timeline: CourseTimeline, isMute: boolean): Promise<void> {
    const view = await this.buildView(timeline, isMute);
    if (this.active) {
      try {
        await liveViewManager.updateLiveView(view);
        return;
      } catch (error) {
        const code = (error as BusinessError).code;
        if (code === 1003500011) {
          await this.bumpSequenceFromActive();
          const retried = await this.buildView(timeline, isMute);
          try {
            await liveViewManager.updateLiveView(retried);
            return;
          } catch (retryError) {
            const retryCode = (retryError as BusinessError).code;
            if (retryCode !== 1003500009 && retryCode !== 1003500010) {
              throw retryError as Error;
            }
            this.active = false;
            await liveViewManager.startLiveView(await this.buildView(timeline, isMute));
            return;
          }
        }
        if (code !== 1003500009 && code !== 1003500010) {
          throw error as Error;
        }
        this.active = false;
        await liveViewManager.startLiveView(view);
        return;
      }
    }
    try {
      await liveViewManager.startLiveView(view);
    } catch (error) {
      if ((error as BusinessError).code !== 1003500006) {
        throw error as Error;
      }
      try {
        await liveViewManager.updateLiveView(view);
      } catch (updateError) {
        if ((updateError as BusinessError).code !== 1003500011) {
          throw updateError as Error;
        }
        await this.bumpSequenceFromActive();
        await liveViewManager.updateLiveView(await this.buildView(timeline, isMute));
      }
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
        firstContent: '上课时间',
        lastTitle: timeline.endLabel || timeline.session.endTime || '--:--',
        lastContent: '下课时间',
        style: liveViewManager.FlightLayoutStyle.STYLE_FLIGHT_EMPHASIS,
        spaceType: liveViewManager.SpaceType.SPACE_TYPE_TEXT,
        spaceText: timeline.spaceText || '即将上课',
        isHorizontalLineDisplayed: true
      };
      if (timeline.additionalText.length > 0) {
        flightLayout.additionalText = timeline.additionalText;
      }
      layoutData = flightLayout;
    } else if (timeline.phase === 'current') {
      layoutData = {
        layoutType: liveViewManager.LayoutType.LAYOUT_TYPE_PROGRESS,
        progress: Math.round(timeline.progress),
        color: timeline.accentColor,
        backgroundColor: timeline.trackBackgroundColor,
        lineType: liveViewManager.LineType.LINE_TYPE_THICK_SOLID_LINE,
        indicatorType: liveViewManager.IndicatorType.INDICATOR_TYPE_UNDISPLAYED,
        nodeIcons: ['course_node_empty.png', 'course_node_empty.png']
      };
    } else {
      layoutData = {
        layoutType: liveViewManager.LayoutType.LAYOUT_TYPE_PROGRESS,
        progress: 100,
        color: timeline.accentColor,
        backgroundColor: timeline.trackBackgroundColor,
        lineType: liveViewManager.LineType.LINE_TYPE_THICK_SOLID_LINE,
        indicatorType: liveViewManager.IndicatorType.INDICATOR_TYPE_UNDISPLAYED,
        nodeIcons: ['course_node_empty.png', 'course_node_empty.png']
      };
    }

    const clickAction = await wantAgent.getWantAgent({
      wants: [{
        bundleName: 'com.CompanyName.UniversityTodos',
        abilityName: 'EntryAbility',
        parameters: { target: 'timetable' }
      }],
      actionType: wantAgent.OperationType.START_ABILITIES,
      requestCode: 0,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    });

    const contentParts: liveViewManager.RichText[] = [];
    if (timeline.contentHighlight.length > 0) {
      if (timeline.contentPrefix.length > 0) {
        contentParts.push({ text: timeline.contentPrefix });
      }
      contentParts.push({ text: timeline.contentHighlight, textColor: timeline.accentColor });
      if (timeline.contentSuffix.length > 0) {
        contentParts.push({ text: timeline.contentSuffix });
      }
    } else {
      contentParts.push({ text: timeline.contentText.length > 0 ? timeline.contentText : timeline.detail });
    }

    const primary: liveViewManager.PrimaryData = {
      title: timeline.title,
      content: contentParts,
      keepTime: timeline.phase === 'after' ? timeline.keepSeconds : 0,
      aliveTime: timeline.aliveSeconds,
      clickAction,
      layoutData
    };
    if (timeline.extensionText.length > 0) {
      primary.extensionData = {
        type: liveViewManager.ExtensionType.EXTENSION_TYPE_CAPSULE_TEXT,
        text: timeline.extensionText,
        clickAction
      };
    }

    const data: liveViewManager.LiveViewData = {
      primary,
      external: {
        title: timeline.title,
        content: [{ text: timeline.contentText.length > 0 ? timeline.contentText : timeline.detail }],
        backgroundColor: timeline.externalBgColor
      }
    };
    if (timeline.phase === 'after' || timeline.phase === 'stopped') {
      data.capsule = {
        type: liveViewManager.CapsuleType.CAPSULE_TYPE_TEXT,
        status: -1,
        icon: 'course_capsule.png',
        title: timeline.capsuleTitle || '已下课',
        content: timeline.capsuleContent || '已下课',
        backgroundColor: timeline.accentColor
      };
    } else {
      data.capsule = {
        type: liveViewManager.CapsuleType.CAPSULE_TYPE_TIMER,
        status: 1,
        icon: 'course_capsule.png',
        content: timeline.capsuleContent || (timeline.phase === 'current' ? '下课' : '将上课'),
        time: timeline.timerMs,
        isCountdown: timeline.countdown,
        isPaused: false,
        backgroundColor: timeline.accentColor,
        isContentDisplayed: true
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
      closing.extensionText = '已结束';
      closing.capsuleTitle = '已结束';
      closing.capsuleContent = '已结束';
      closing.accentColor = '#FF0B8A5E';
      closing.trackBackgroundColor = '#240B8A5E';
      closing.externalBgColor = '#EEF8F4';
      closing.progress = 100;
      closing.keepSeconds = 0;
      closing.aliveSeconds = 15;
    }
    try {
      await liveViewManager.stopLiveView(await this.buildView(closing, true));
    } catch (error) {
      const code = (error as BusinessError).code;
      if (code === 1003500011) {
        await this.bumpSequenceFromActive();
        try {
          await liveViewManager.stopLiveView(await this.buildView(closing, true));
        } catch (retryError) {
          const retryCode = (retryError as BusinessError).code;
          if (retryCode !== 1003500009 && retryCode !== 1003500010) {
            throw retryError as Error;
          }
        }
      } else if (code !== 1003500009 && code !== 1003500010) {
        throw error as Error;
      }
    }
    this.active = false;
    this.key = '';
    this.phase = '';
    this.cleaned = true;
    this.lastFingerprint = '';
  }
}

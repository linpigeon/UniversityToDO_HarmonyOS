import { FormExtensionAbility, formBindingData, formInfo, formProvider } from '@kit.FormKit';
import { ConfigurationConstant, Want } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WidgetData } from './WidgetData';
import { WidgetSession, WidgetTodo } from './WidgetModels';

const WIDGET_STATE_PREFS = 'university_widget_state';
const COURSE_WIDGET_NAME = 'university_course_widget';
const TODO_WIDGET_NAME = 'university_todo_widget';

class WidgetPayload {
  items: WidgetTodo[] = [];
  sessions: WidgetSession[] = [];
  tab: string = 'myday';
  dark: boolean = false;
  dimension: number = 3;
  dateLabel: string = '';
  weekLabel: string = '';
  totalCount: number = 0;
  overdueCount: number = 0;
}

export default class UniversityFormAbility extends FormExtensionAbility {
  private tabs: Map<string, string> = new Map<string, string>();
  private dimensions: Map<string, number> = new Map<string, number>();
  private names: Map<string, string> = new Map<string, string>();

  onAddForm(want: Want): formBindingData.FormBindingData {
    const reported = UniversityFormAbility.safeDimension(
      Number(want.parameters?.[formInfo.FormParam.DIMENSION_KEY] ?? 3));
    const width = Number(want.parameters?.[formInfo.FormParam.WIDTH_KEY] ?? 0);
    const dimension = width > 0 && width < 800 ? 2 : reported;
    const formId = String(want.parameters?.[formInfo.FormParam.IDENTITY_KEY] ?? '');
    const formName = String(want.parameters?.[formInfo.FormParam.NAME_KEY] ?? '');
    if (formId.length > 0) {
      this.dimensions.set(formId, dimension);
      const existingTab = this.getTab(formId);
      this.tabs.set(formId, existingTab);
      if (formName.length > 0) {
        this.names.set(formId, formName);
      }
      this.persistFormStateSync(formId, existingTab, dimension, formName, false);
    }
    return formBindingData.createFormBindingData(this.payload(formId, dimension, formName));
  }

  onFormEvent(formId: string, message: string): void {
    let target = message;
    let action = '';
    let todoId = '';
    try {
      const params = JSON.parse(message) as Record<string, string>;
      action = params['action'] ?? '';
      todoId = params['todoId'] ?? '';
      target = params['target'] ?? '';
    } catch {
    }
    if (action === 'toggleDone' && todoId.length > 0) {
      this.handleToggleTodoDone(formId, todoId).catch((err: Object) => {
        hilog.error(0x0000, 'UniversityWidget', 'Failed to toggle todo %{public}s: %{public}s',
          todoId, JSON.stringify(err));
        this.refresh(formId);
      });
      return;
    }
    if (target === 'planned' || target === 'announcement' || target === 'myday') {
      this.tabs.set(formId, target);
      this.persistFormStateSync(formId, target, this.getDimension(formId), this.getFormName(formId), true);
    }
    this.refresh(formId);
  }

  private async handleToggleTodoDone(formId: string, todoId: string): Promise<void> {
    const database = WidgetData.open(this.context);
    await WidgetData.toggleTodoDone(database, todoId, this.getTab(formId));
    this.refresh(formId);
    this.names.forEach((name: string, id: string) => {
      if (id !== formId && name === TODO_WIDGET_NAME) {
        this.refresh(id);
      }
    });
  }

  onUpdateForm(formId: string): void {
    this.refresh(formId);
  }

  onSizeChanged(formId: string, newDimension: formInfo.FormDimension, _newRect: formInfo.Rect): void {
    const dimension = UniversityFormAbility.safeDimension(newDimension);
    this.dimensions.set(formId, dimension);
    this.persistFormStateSync(formId, this.getTab(formId), dimension, this.getFormName(formId), true);
    this.refresh(formId);
  }

  onRemoveForm(formId: string): void {
    this.tabs.delete(formId);
    this.dimensions.delete(formId);
    this.names.delete(formId);
    try {
      const prefs = preferences.getPreferencesSync(this.context, { name: WIDGET_STATE_PREFS });
      prefs.deleteSync(`tab_${formId}`);
      prefs.deleteSync(`dim_${formId}`);
      prefs.deleteSync(`name_${formId}`);
      prefs.flush().catch(() => {});
    } catch {
    }
  }

  private refresh(formId: string): void {
    const dimension = this.getDimension(formId);
    const formName = this.getFormName(formId);
    formProvider.updateForm(formId, formBindingData.createFormBindingData(this.payload(formId, dimension, formName)))
      .catch((err: Object) => {
        hilog.error(0x0000, 'UniversityWidget', 'Failed to update form %{public}s: %{public}s',
          formId, JSON.stringify(err));
      });
  }

  private payload(formId: string, dimension: number, formName?: string): WidgetPayload {
    const payload = new WidgetPayload();
    payload.tab = this.getTab(formId);
    payload.dimension = dimension;
    payload.dateLabel = WidgetData.dateLabel();
    const resolvedName = formName !== undefined && formName.length > 0 ? formName : this.getFormName(formId);
    try {
      const database = WidgetData.open(this.context);
      const theme = database.loadSettings().themeModeIndex;
      payload.dark = theme === 1 || (theme === 2 &&
        this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
      payload.dateLabel = WidgetData.dateLabel();
      payload.weekLabel = WidgetData.weekLabel(database);
      if (resolvedName === COURSE_WIDGET_NAME) {
        const sessions = WidgetData.upcoming(database, payload.dark);
        payload.sessions = sessions;
        payload.totalCount = sessions.length;
      } else if (resolvedName === TODO_WIDGET_NAME) {
        const summary = WidgetData.todoSummary(database, payload.tab, payload.dark);
        payload.items = summary.rows;
        payload.totalCount = summary.totalCount;
        payload.overdueCount = summary.overdueCount;
      } else {
        const sessions = WidgetData.upcoming(database, payload.dark);
        const summary = WidgetData.todoSummary(database, payload.tab, payload.dark);
        payload.sessions = sessions;
        payload.items = summary.rows;
        payload.totalCount = summary.totalCount;
        payload.overdueCount = summary.overdueCount;
      }
    } catch {
      payload.weekLabel = '';
      payload.totalCount = 0;
      payload.overdueCount = 0;
      hilog.error(0x0000, 'UniversityWidget', 'Failed to load widget payload');
    }
    return payload;
  }

  private getTab(formId: string): string {
    const cached = this.tabs.get(formId);
    if (cached !== undefined) {
      return cached;
    }
    try {
      const prefs = preferences.getPreferencesSync(this.context, { name: WIDGET_STATE_PREFS });
      const stored = prefs.getSync(`tab_${formId}`, 'myday');
      if (typeof stored === 'string' && (stored === 'myday' || stored === 'planned' || stored === 'announcement')) {
        this.tabs.set(formId, stored);
        return stored;
      }
    } catch {
    }
    return 'myday';
  }

  private getDimension(formId: string): number {
    const cached = this.dimensions.get(formId);
    if (cached !== undefined) {
      return cached;
    }
    try {
      const prefs = preferences.getPreferencesSync(this.context, { name: WIDGET_STATE_PREFS });
      const stored = Number(prefs.getSync(`dim_${formId}`, 3));
      const safe = UniversityFormAbility.safeDimension(stored);
      this.dimensions.set(formId, safe);
      return safe;
    } catch {
    }
    return 3;
  }

  private getFormName(formId: string): string {
    const cached = this.names.get(formId);
    if (cached !== undefined) {
      return cached;
    }
    try {
      const prefs = preferences.getPreferencesSync(this.context, { name: WIDGET_STATE_PREFS });
      const stored = prefs.getSync(`name_${formId}`, '');
      if (typeof stored === 'string' && stored.length > 0) {
        this.names.set(formId, stored);
        return stored;
      }
    } catch {
    }
    return '';
  }

  private persistFormStateSync(formId: string, tab: string, dimension: number, formName: string, flushNow: boolean): void {
    if (formId.length === 0) {
      return;
    }
    try {
      const prefs = preferences.getPreferencesSync(this.context, { name: WIDGET_STATE_PREFS });
      prefs.putSync(`tab_${formId}`, tab);
      prefs.putSync(`dim_${formId}`, dimension);
      if (formName.length > 0) {
        prefs.putSync(`name_${formId}`, formName);
      }
      if (flushNow) {
        prefs.flush().catch(() => {});
      }
    } catch {
    }
  }

  private static safeDimension(value: number): number {
    return value >= 2 && value <= 4 ? Math.round(value) : 3;
  }
}

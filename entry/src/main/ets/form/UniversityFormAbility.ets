import { FormExtensionAbility, formBindingData, formProvider } from '@kit.FormKit';
import { WidgetData, WidgetSession, WidgetTodo } from './WidgetData';

class WidgetPayload {
  items: WidgetTodo[] = [];
  sessions: WidgetSession[] = [];
  dark: boolean = false;
  tab: string = 'myday';
}

export default class UniversityFormAbility extends FormExtensionAbility {
  private tabs: Map<string, string> = new Map<string, string>();

  onAddForm(): formBindingData.FormBindingData {
    return formBindingData.createFormBindingData(this.payload(''));
  }

  onFormEvent(formId: string, message: string): void {
    let target = message;
    try {
      const params = JSON.parse(message) as Record<string, string>;
      target = params.target ?? '';
    } catch {
    }
    if (target === 'planned' || target === 'announcement' || target === 'myday') {
      this.tabs.set(formId, target);
    }
    formProvider.updateForm(formId, formBindingData.createFormBindingData(this.payload(formId)));
  }

  onUpdateForm(formId: string): void {
    formProvider.updateForm(formId, formBindingData.createFormBindingData(this.payload(formId)));
  }

  onRemoveForm(formId: string): void {
    this.tabs.delete(formId);
  }

  private payload(formId: string): WidgetPayload {
    const database = WidgetData.open(this.context);
    const payload = new WidgetPayload();
    payload.tab = this.tabs.get(formId) ?? 'myday';
    payload.items = WidgetData.todoRows(database, payload.tab);
    payload.sessions = WidgetData.upcoming(database);
    payload.dark = database.loadSettings().themeModeIndex === 1;
    return payload;
  }
}

export async function finishRestore(configure: () => Promise<string>, reminders: () => Promise<string>): Promise<string[]> {
  const warnings: string[] = [];
  try {
    const result = await configure();
    if (result.indexOf('失败') >= 0) warnings.push(result);
  } catch (error) { warnings.push(`后台同步设置未更新：${(error as Error).message}`); }
  try {
    const result = await reminders();
    if (result.length > 0) warnings.push(result);
  } catch (error) { warnings.push(`提醒未更新：${(error as Error).message}`); }
  return warnings;
}

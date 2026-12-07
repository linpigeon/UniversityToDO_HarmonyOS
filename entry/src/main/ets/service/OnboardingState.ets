export function onboardingInitialState(stored: string, hasExistingData: boolean): string {
  if (stored === 'pending' || stored === 'done') return stored;
  return hasExistingData ? 'done' : 'pending';
}

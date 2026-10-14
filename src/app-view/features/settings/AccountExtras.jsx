/* Settings → Account (appended): appearance. */
import { DS } from '@/ds';
import { Section } from '../ui';
import { setPref } from './shared';

const THEMES = [
  { value: 'system', label: 'System' },
  { value: 'light', label: 'Light' },
  { value: 'dark', label: 'Dark' },
];

export function AccountExtras({ v }) {
  const current = (v.ctrl.S.prefs || {}).theme;
  const value = THEMES.some((t) => t.value === current) ? current : 'system';
  const set = (next) => {
    setPref(v.ctrl, 'theme', next);
    if (typeof window !== 'undefined') window.taskeniTheme?.apply(next);
  };
  return (
    <Section title="Appearance" description="System follows your device’s light or dark setting. Applies on every device you sign in on.">
      <DS.Select label="Theme" value={value} options={THEMES} onChange={set} />
    </Section>
  );
}

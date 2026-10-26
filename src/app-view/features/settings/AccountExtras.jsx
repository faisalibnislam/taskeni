/* Settings → Preferences: appearance (light, dark, or follow the system). */
import { DS } from '@/ds';
import { Section } from '../ui';
import { FULL, SettingRow, setPref } from './shared';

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
    <Section title="Appearance" description="Applies on every device you sign in on.">
      <SettingRow first label="Theme" help="Light, dark, or System to follow your device’s setting.">
        <DS.Select size="sm" style={FULL} value={value} options={THEMES} onChange={set} />
      </SettingRow>
    </Section>
  );
}

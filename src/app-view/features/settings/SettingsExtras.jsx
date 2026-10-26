/*
 * Settings screens added on top of the design: mounted at the end of ScrSettings as
 * <SettingsExtras v={v} />. New tabs (integrations, developers, audit) render here in full; the other
 * tabs get sections appended below the design's own.
 */
import { IntegrationsTab } from './IntegrationsTab';
import { DevelopersTab } from './DevelopersTab';
import { NotificationsExtras } from './NotificationsExtras';
import { DataExtras } from './DataExtras';
import { WorkspaceExtras } from './WorkspaceExtras';
import { AccountExtras } from './AccountExtras';
import { BillingTab } from './BillingTab';
import { AuditTab } from './AuditTab';
import { SectionBoundary } from './shared';

const TABS = {
  billing: { Body: BillingTab, appended: false },
  integrations: { Body: IntegrationsTab, appended: false },
  developers: { Body: DevelopersTab, appended: false },
  audit: { Body: AuditTab, appended: false },
  notifications: { Body: NotificationsExtras, appended: true },
  data: { Body: DataExtras, appended: true },
  workspace: { Body: WorkspaceExtras, appended: true },
  account: { Body: AccountExtras, appended: true },
};

export function SettingsExtras({ v }) {
  const tab = v && v.set && v.set.tab;
  const entry = TABS[tab];
  if (!entry || !v.ctrl || !v.ctrl.S || !v.ctrl.S.currentWorkspaceId) return null;
  const { Body, appended } = entry;
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '16px', marginTop: appended ? '16px' : 0, minWidth: 0 }}>
      <SectionBoundary key={tab}>
        <Body v={v} />
      </SectionBoundary>
    </div>
  );
}

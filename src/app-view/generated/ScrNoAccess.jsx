/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs, and maintained by hand since. */
/* eslint-disable */
import { Fragment } from 'react';
import { DS } from '@/ds';

export default function ScrNoAccess({ v }) {
  return (
    <div style={{ flex: "1", display: "flex", alignItems: "center", justifyContent: "center", padding: "40px" }}>
                <DS.PermissionMessage title={v.noAccess?.title} description={v.noAccess?.body} requestedFrom={v.noAccess?.from} layout="page" action={v.noAccess?.action} />
              </div>
  );
}

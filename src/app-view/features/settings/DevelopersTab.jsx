/* Settings → API & AI agents: the MCP connector and the REST API. */
import { useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { McpSection } from './McpSection';
import { RestSection } from './RestSection';
import { SectionBoundary, siteOrigin, useWs } from './shared';

export function DevelopersTab({ v }) {
  const { wsId } = useWs(v);
  const status = useQuery(api.slack.status, wsId ? { wsId } : 'skip');
  const site = siteOrigin(status?.siteUrl);
  return (
    <>
      <SectionBoundary title="AI agents"><McpSection v={v} site={site} /></SectionBoundary>
      <SectionBoundary title="REST API"><RestSection v={v} site={site} /></SectionBoundary>
    </>
  );
}

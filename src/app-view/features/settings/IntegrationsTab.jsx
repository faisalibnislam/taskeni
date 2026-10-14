/* Settings → Integrations: Slack, GitHub, and outgoing webhooks. */
import { useEffect } from 'react';
import { useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { SlackSection } from './SlackSection';
import { GitHubSection } from './GitHubSection';
import { WebhooksSection } from './WebhooksSection';
import { SectionBoundary, useWs } from './shared';

const SLACK_RESULT = {
  connected: { tone: 'success', title: 'Slack connected', description: 'Pick the events and boards to post below.' },
  error: { tone: 'error', title: 'Slack didn’t connect', description: 'Slack returned an error. Try again.' },
  expired: { tone: 'error', title: 'Slack didn’t connect', description: 'The request expired. Start again from this page.' },
  cancelled: { tone: 'default', title: 'Slack connection cancelled' },
};

/** Shows the result of the Slack OAuth round trip (?slack=…) once, then drops it from the URL. */
function useSlackResultToast(v) {
  useEffect(() => {
    const params = new URLSearchParams(window.location.search);
    const result = SLACK_RESULT[params.get('slack')];
    if (!params.has('slack')) return;
    params.delete('slack');
    const qs = params.toString();
    window.history.replaceState(window.history.state, '', window.location.pathname + (qs ? '?' + qs : '') + window.location.hash);
    if (result) v.ctrl.pushToast(result);
  }, [v.ctrl]);
}

export function IntegrationsTab({ v }) {
  const { wsId, canManage } = useWs(v);
  const status = useQuery(api.slack.status, wsId ? { wsId } : 'skip');
  useSlackResultToast(v);
  return (
    <>
      <SectionBoundary title="Slack"><SlackSection v={v} wsId={wsId} canManage={canManage} status={status} /></SectionBoundary>
      <SectionBoundary title="GitHub"><GitHubSection v={v} wsId={wsId} canManage={canManage} status={status} /></SectionBoundary>
      <SectionBoundary title="Webhooks"><WebhooksSection v={v} wsId={wsId} canManage={canManage} /></SectionBoundary>
    </>
  );
}

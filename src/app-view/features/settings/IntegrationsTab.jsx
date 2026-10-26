/* Settings → Integrations: the toast after Slack's OAuth round trip (the page itself is in SettingsPage.jsx). */
import { useEffect } from 'react';

const SLACK_RESULT = {
  connected: { tone: 'success', title: 'Slack connected', description: 'Pick the events and boards to post below.' },
  error: { tone: 'error', title: 'Slack didn’t connect', description: 'Slack returned an error. Try again.' },
  expired: { tone: 'error', title: 'Slack didn’t connect', description: 'The request expired. Start again from this page.' },
  cancelled: { tone: 'default', title: 'Slack connection cancelled' },
};

/** Shows the result of the Slack OAuth round trip (?slack=…) once, then drops it from the URL. */
export function useSlackResultToast(v) {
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

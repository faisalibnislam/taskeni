/*
 * One screen's data failing (a Reports or Team query that timed out) used to replace the whole app
 * with the last-resort "Something went wrong" page, sidebar and open work included. This keeps the
 * failure inside the screen, with a way to try again. It still goes to Sentry, as before.
 */
import { Component } from 'react';
import * as Sentry from '@sentry/nextjs';
import { DS } from '@/ds';

export default class ScreenBoundary extends Component {
  constructor(props) {
    super(props);
    this.state = { failed: false };
  }

  static getDerivedStateFromError() {
    return { failed: true };
  }

  componentDidCatch(error) {
    Sentry.captureException(error);
  }

  render() {
    if (!this.state.failed) return this.props.children;
    return (
      <div role="alert" className="tkpage" style={{ paddingTop: 92, paddingLeft: 'var(--pad-page-x)', paddingRight: 'var(--pad-page-x)' }}>
        <DS.ErrorState
          layout="page"
          title="This page couldn’t load"
          description="Your work is safe. Try again in a moment."
          action={<DS.Button variant="secondary" onClick={() => this.setState({ failed: false })}>Try again</DS.Button>}
        />
      </div>
    );
  }
}

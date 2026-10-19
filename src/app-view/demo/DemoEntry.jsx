'use client';

import dynamic from 'next/dynamic';

// Client-only, like the app itself.
const DemoApp = dynamic(() => import('./DemoApp'), { ssr: false });

export default function DemoEntry() {
  return <DemoApp />;
}

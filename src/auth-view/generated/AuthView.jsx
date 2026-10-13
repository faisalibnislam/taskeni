/* Generated from Taskeni Auth.dc.html by scripts/convert-dc.mjs. Edit the generator or regenerate rather than hand-editing structure. */
/* eslint-disable */
import { Fragment } from 'react';
import { DS } from '@/ds';
import AuthReady from './AuthReady';

export default function AuthView({ v }) {
  return (
    <>
    {v.ready ? <AuthReady v={v} /> : null}
    </>
  );
}

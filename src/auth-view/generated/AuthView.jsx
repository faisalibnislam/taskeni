/* Generated from Taskeni Auth.dc.html by scripts/convert-dc.mjs, and maintained by hand since. */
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

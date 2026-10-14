import { describe, expect, it, vi } from 'vitest';
import { installPushApi, onOnlineChange, registerServiceWorker, sameOriginPath, setBadge, toBase64Url, urlBase64ToUint8Array } from './pwa';

// A real-looking VAPID public key: 65 bytes, uncompressed P-256 point (0x04 prefix).
const VAPID = 'BEl62iUYgUivxIkv69yViEuiBIa-Ib9-SkvMeAtA3LFgDzkrxZJjSgSnfckjBJuBkr3qBUYIHBQFLXYp5Nksh8U';

describe('urlBase64ToUint8Array', () => {
  it('decodes an unpadded base64url VAPID key', () => {
    const bytes = urlBase64ToUint8Array(VAPID);
    expect(bytes).toBeInstanceOf(Uint8Array);
    expect(bytes.length).toBe(65);
    expect(bytes[0]).toBe(0x04);
  });

  it('handles the url-safe alphabet and missing padding', () => {
    // 0xfb 0xff 0xbf → "+/+/" in base64, "-_-_" in base64url
    expect([...urlBase64ToUint8Array('-_-_')]).toEqual([0xfb, 0xff, 0xbf]);
    expect([...urlBase64ToUint8Array('AQ')]).toEqual([1]);
    expect([...urlBase64ToUint8Array('AQI')]).toEqual([1, 2]);
    expect([...urlBase64ToUint8Array('AQID')]).toEqual([1, 2, 3]);
    expect([...urlBase64ToUint8Array('AQ==')]).toEqual([1]);
  });

  it('returns an empty array for empty input', () => {
    expect(urlBase64ToUint8Array('').length).toBe(0);
    expect(urlBase64ToUint8Array(undefined).length).toBe(0);
  });
});

describe('toBase64Url', () => {
  it('encodes without padding and with the url-safe alphabet', () => {
    expect(toBase64Url(new Uint8Array([0xfb, 0xff, 0xbf]))).toBe('-_-_');
    expect(toBase64Url(new Uint8Array([1]))).toBe('AQ');
    expect(toBase64Url(new Uint8Array([1, 2]))).toBe('AQI');
  });

  it('accepts ArrayBuffers and offset views', () => {
    expect(toBase64Url(new Uint8Array([1, 2, 3]).buffer)).toBe('AQID');
    const backing = new Uint8Array([9, 9, 1, 2, 3, 9]);
    expect(toBase64Url(new Uint8Array(backing.buffer, 2, 3))).toBe('AQID');
    expect(toBase64Url(new DataView(backing.buffer, 2, 3))).toBe('AQID');
  });

  it('returns "" for null (getKey on an unsupported browser)', () => {
    expect(toBase64Url(null)).toBe('');
  });

  it('round-trips with urlBase64ToUint8Array', () => {
    expect(toBase64Url(urlBase64ToUint8Array(VAPID))).toBe(VAPID);
    const random = Uint8Array.from({ length: 300 }, (_, i) => (i * 37 + 11) & 0xff);
    expect([...urlBase64ToUint8Array(toBase64Url(random))]).toEqual([...random]);
  });
});

describe('sameOriginPath', () => {
  const origin = 'https://app.taskeni.com';
  it('keeps paths, query and hash on the same origin', () => {
    expect(sameOriginPath('/b/1/t/2?x=1#c', origin)).toBe('/b/1/t/2?x=1#c');
    expect(sameOriginPath('https://app.taskeni.com/inbox', origin)).toBe('/inbox');
  });
  it('rejects other origins and junk', () => {
    expect(sameOriginPath('https://evil.example/inbox', origin)).toBeNull();
    expect(sameOriginPath('//evil.example/inbox', origin)).toBeNull();
    expect(sameOriginPath('javascript:alert(1)', origin)).toBeNull();
    expect(sameOriginPath('', origin)).toBeNull();
    expect(sameOriginPath(undefined, origin)).toBeNull();
  });
});

describe('server-safe no-ops (no window/navigator)', () => {
  it('registerServiceWorker resolves null', async () => {
    await expect(registerServiceWorker()).resolves.toBeNull();
  });
  it('setBadge and onOnlineChange do nothing', async () => {
    await expect(setBadge(3)).resolves.toBeUndefined();
    const off = onOnlineChange(() => {});
    expect(typeof off).toBe('function');
    off();
  });
  it('installPushApi reports unsupported and never calls Convex', async () => {
    const client = { query: vi.fn(), mutation: vi.fn() };
    const push = installPushApi(client, { push: {} });
    expect(push.supported()).toBe(false);
    expect(push.permission()).toBe('unsupported');
    await expect(push.enable()).resolves.toBe(false);
    await expect(push.disable()).resolves.toBe(false);
    expect(client.query).not.toHaveBeenCalled();
    expect(client.mutation).not.toHaveBeenCalled();
  });
});

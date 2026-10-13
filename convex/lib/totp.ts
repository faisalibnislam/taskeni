/* RFC 6238 time-based one-time codes (SHA-1, 6 digits, 30-second steps) on Web Crypto. */

const B32 = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";

export function base32Encode(bytes: Uint8Array): string {
  let bits = 0;
  let val = 0;
  let out = "";
  for (let i = 0; i < bytes.length; i++) {
    val = ((val << 8) | bytes[i]) & 0xffff;
    bits += 8;
    while (bits >= 5) {
      out += B32[(val >>> (bits - 5)) & 31];
      bits -= 5;
    }
  }
  if (bits > 0) out += B32[(val << (5 - bits)) & 31];
  return out;
}

export function base32Decode(s: string): Uint8Array<ArrayBuffer> {
  let bits = 0;
  let val = 0;
  const out: number[] = [];
  const c = String(s).replace(/[\s=-]/g, "").toUpperCase();
  for (let i = 0; i < c.length; i++) {
    const v = B32.indexOf(c[i]);
    if (v < 0) continue;
    val = ((val << 5) | v) & 0xffff;
    bits += 5;
    if (bits >= 8) {
      out.push((val >>> (bits - 8)) & 255);
      bits -= 8;
    }
  }
  return new Uint8Array(out) as Uint8Array<ArrayBuffer>;
}

export function newSecret(): string {
  const bytes = new Uint8Array(20);
  crypto.getRandomValues(bytes);
  return base32Encode(bytes);
}

export async function totpAt(secret: string, step: number): Promise<string> {
  const key = await crypto.subtle.importKey("raw", base32Decode(secret), { name: "HMAC", hash: "SHA-1" }, false, ["sign"]);
  const msg = new ArrayBuffer(8);
  const dv = new DataView(msg);
  dv.setUint32(0, Math.floor(step / 4294967296));
  dv.setUint32(4, step >>> 0);
  const h = new Uint8Array(await crypto.subtle.sign("HMAC", key, msg));
  const o = h[h.length - 1] & 15;
  const n = ((h[o] & 127) << 24) | (h[o + 1] << 16) | (h[o + 2] << 8) | h[o + 3];
  return String(n % 1000000).padStart(6, "0");
}

/** Accepts the current code and one step either side, to allow for clock drift. */
export async function checkTotp(secret: string, code: string, now = Date.now()): Promise<boolean> {
  const c = String(code || "").replace(/\D/g, "");
  if (c.length !== 6) return false;
  const step = Math.floor(now / 30000);
  for (const d of [-1, 0, 1]) if ((await totpAt(secret, step + d)) === c) return true;
  return false;
}

export function otpauthUrl(secret: string, account: string, issuer = "Taskeni"): string {
  return `otpauth://totp/${encodeURIComponent(issuer)}:${encodeURIComponent(account)}?secret=${secret}&issuer=${encodeURIComponent(issuer)}&algorithm=SHA1&digits=6&period=30`;
}

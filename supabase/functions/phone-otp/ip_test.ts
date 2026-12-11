import { clientIp } from './ip.ts';

function assertEquals<T>(actual: T, expected: T) {
  if (actual !== expected) {
    throw new Error(`expected ${expected}, got ${actual}`);
  }
}

Deno.test('prefers cf-connecting-ip', () => {
  const headers = new Headers({
    'cf-connecting-ip': '203.0.113.10',
    'x-forwarded-for': '198.51.100.1, 203.0.113.10',
  });
  assertEquals(clientIp(headers), '203.0.113.10');
});

Deno.test('uses the last x-forwarded-for entry, not the caller-supplied first one', () => {
  const headers = new Headers({
    'x-forwarded-for': '1.2.3.4, 198.51.100.7',
  });
  assertEquals(clientIp(headers), '198.51.100.7');
});

Deno.test('falls back to x-real-ip', () => {
  const headers = new Headers({ 'x-real-ip': '192.0.2.44' });
  assertEquals(clientIp(headers), '192.0.2.44');
});

Deno.test('returns unknown when no address header is present', () => {
  assertEquals(clientIp(new Headers()), 'unknown');
});

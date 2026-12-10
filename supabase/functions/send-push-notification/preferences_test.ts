import { shouldSendPush } from './preferences.ts';

function assert(condition: boolean, message: string) {
  if (!condition) throw new Error(message);
}

Deno.test('missing preferences default to sending', () => {
  assert(shouldSendPush(null, 'text'), 'null preferences must allow push');
});

Deno.test('disabled messages block chat pushes', () => {
  assert(
    !shouldSendPush({ messages: false }, 'text'),
    'messages=false must block a text push',
  );
  assert(
    !shouldSendPush({ messages: false }, 'voice'),
    'messages=false must block a voice push',
  );
});

Deno.test('disabled offers block offer pushes only', () => {
  assert(
    !shouldSendPush({ offers: false }, 'offer'),
    'offers=false must block an offer push',
  );
  assert(
    shouldSendPush({ offers: false }, 'text'),
    'offers=false must not block a text push',
  );
});

Deno.test('messages=false does not block offers', () => {
  assert(
    shouldSendPush({ messages: false }, 'offer'),
    'offers are controlled by the offers flag',
  );
});

// Run with node --test scripts/qa/admin-login-html.test.mjs after building @auvora/admin.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

test('admin sign-in is visible but inactive before JavaScript loads', async () => {
  const path = new URL('../../apps/admin/.next/server/app/login.html', import.meta.url);
  const html = await readFile(path, 'utf8');
  // Ignore the serialized React payload. Only the initial browser markup counts.
  const main = html
    .replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, '')
    .match(/<main\b[^>]*>([\s\S]*?)<\/main>/i)?.[1];
  assert.ok(main, 'Missing sign-in landmark');
  assert.match(main, /<h1\b[^>]*>Administrator sign in<\/h1>/i);
  for (const type of ['email', 'password', 'submit']) {
    const tag = type === 'submit' ? 'button' : 'input';
    const control = main.match(
      new RegExp('<' + tag + '\\b[^>]*\\btype="' + type + '"[^>]*>', 'i'),
    )?.[0];
    assert.ok(control, 'Missing ' + type + ' control');
    assert.match(control, /\sdisabled(?:=|\s|>)/i);
  }
  assert.match(main, /<noscript\b[^>]*>[^<]*JavaScript/i);
});

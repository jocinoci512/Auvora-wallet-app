// Run after building @auvora/web. Check the HTML a browser sees before hydration.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

for (const route of ['login', 'register']) {
  test(route + ' shows labeled, inactive fields before scripts arrive', async () => {
    const path = new URL(
      '../../apps/web/.next/server/app/auth/' + route + '.html',
      import.meta.url,
    );
    const markup = (await readFile(path, 'utf8')).replace(
      /<script\b[^>]*>[\s\S]*?<\/script>/gi,
      '',
    );
    const form = markup.match(/<form\b[^>]*>[\s\S]*?<\/form>/i)?.[0];
    assert.ok(form, 'Account form is missing from the initial HTML');
    assert.match(form, /<input\b[^>]*type="email"/);
    assert.match(form, /<label\b[^>]*for="auth-password">Password<\/label>/);
    assert.match(form, /<input\b[^>]*id="auth-password"[^>]*type="password"/);
    assert.match(form, /<button\b[^>]*aria-controls="auth-password"/);
    assert.match(form, /<button\b[^>]*type="submit"/);
    for (const [control] of form.matchAll(/<(?:button|input)\b[^>]*>/g)) {
      assert.match(control, /\sdisabled(?:=|\s|>)/);
    }
    if (route === 'register') {
      assert.match(form, /aria-describedby="auth-password-hint"/);
      assert.match(form, /id="auth-password-hint"/);
    }
  });
}

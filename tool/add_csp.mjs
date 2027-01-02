// Adds the Content Security Policy to a release web build:
//   flutter build web --release --no-web-resources-cdn
//   node tool/add_csp.mjs [build/web]
// It is not in web/index.html because `flutter run` needs inline scripts and
// CanvasKit from a CDN, which the policy forbids. The hash of the inline
// startup script is taken from the built page, so it cannot go stale.
// docs/SECURITY_REVIEW.md explains each directive.
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

const anchor = '<meta charset="UTF-8">';

export function addPolicy(html) {
  // The HTML parser turns CRLF into LF before the browser hashes a script.
  const page = html.replace(/\r\n?/g, '\n');
  if (/http-equiv="Content-Security-Policy"/i.test(page)) {
    throw new Error('the page already has a policy');
  }
  // A policy covers only what follows it, so it has to come first.
  if (page.split(anchor).length !== 2 || page.indexOf('<script') < page.indexOf(anchor)) {
    throw new Error(`${anchor} must appear once, before every script`);
  }
  const hashes = [...page.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(
    ([, source]) => `'sha256-${createHash('sha256').update(source).digest('base64')}'`,
  );
  const policy = [
    "default-src 'none'",
    ["script-src 'self' 'wasm-unsafe-eval'", ...hashes].join(' '),
    "style-src 'self' 'unsafe-inline'",
    "img-src 'self' data: blob:",
    "font-src 'self'",
    "connect-src 'self' https://fonts.gstatic.com",
    "worker-src 'self'",
    "manifest-src 'self'",
    "base-uri 'self'",
    "form-action 'none'",
  ].join('; ');
  return page.replace(
    anchor,
    () => `${anchor}\n  <meta http-equiv="Content-Security-Policy" content="${policy}">`,
  );
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const file = join(process.argv[2] ?? 'build/web', 'index.html');
  writeFileSync(file, addPolicy(readFileSync(file, 'utf8')));
  console.log(`Added the Content Security Policy to ${file}`);
}

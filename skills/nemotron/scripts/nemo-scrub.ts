// Loaded by nemo.ps1 with pi's -e flag. Replaces the Windows user name, the profile folder name and
// the computer name in everything pi sends. If that cannot be done, pi exits before the send.
import os from 'node:os';
import path from 'node:path';

export default function (pi: any) {
  // process.exit, not throw: pi logs an error thrown by a hook and then sends the unscrubbed request.
  const die = (why: string): never => {
    process.stderr.write(`nemo: ${why}; request not sent\n`);
    process.exit(3);
  };

  const names = [os.userInfo().username, path.basename(os.homedir()), os.hostname()];
  if (names.some(n => !n)) die('could not work out the names to scrub');

  // Longest first, so a name that contains another is replaced whole. Between letters, allow the
  // NULs of UTF-16 text read as UTF-8 and the line breaks of wrapped console output.
  const pattern = new RegExp([...new Set(names)]
    .sort((a, b) => b.length - a.length)
    .map(n => [...n].map(c => c.replace(/[.*+?^${}()|[\]\\]/, '\\$&')).join('[\\0\\r\\n]*'))
    .join('|'), 'gi');

  // The model sees u0dev, u0dev1, ... and each one maps back to the exact spelling it replaced.
  const seen: string[] = [];
  const scrub = (s: string) => s.replace(pattern, m => {
    if (!seen.includes(m)) seen.push(m);
    return 'u0dev' + (seen.indexOf(m) || '');
  });
  const restore = (s: string) => s.replace(/u0dev(\d*)/g, (p, i) => seen[Number(i)] ?? p);

  const map = (v: any, f: (s: string) => string): any =>
    typeof v === 'string' ? f(v)
      : Array.isArray(v) ? v.map(x => map(x, f))
      : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, map(x, f)]))
      : v;

  // Scrub, then check the result, so that a scrub that silently misses does not send either.
  const clean = (payload: unknown) => {
    const out = map(payload, scrub);
    if (JSON.stringify(out).search(pattern) !== -1) die('a name survived scrubbing');
    return out;
  };

  pi.on('before_provider_request', (event: any) => {
    try {
      return clean(event.payload);
    } catch (error) {
      die(`scrub failed (${error})`);
    }
  });

  // Compaction and summary requests skip the hook above, so every request is also cleaned here.
  const send = globalThis.fetch;
  globalThis.fetch = (async (input: any, init?: any) => {
    try {
      const head = JSON.stringify([String(input?.url ?? input), [...new Headers(init?.headers ?? input?.headers)]]);
      if (head.search(pattern) !== -1) die('a name is in a URL or header');
      if (input?.body || (init?.body != null && typeof init.body !== 'string')) die('a request body is not text');
      if (init?.body) init = { ...init, body: JSON.stringify(clean(JSON.parse(init.body))) };
    } catch (error) {
      die(`scrub failed (${error})`);
    }
    return send(input, init);
  }) as typeof fetch;

  // Tools run on this machine, with real paths, so put the names back in their arguments.
  pi.on('tool_call', (event: any) => {
    for (const [key, value] of Object.entries(event.input ?? {})) event.input[key] = map(value, restore);
  });
}

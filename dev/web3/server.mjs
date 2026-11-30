import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { spawn } from 'node:child_process';
import { setTimeout } from 'node:timers/promises';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

const cwd = fileURLToPath(new URL('../..', import.meta.url));
const nativePort = process.env.LEAN_FORMS_NATIVE_PORT ?? '8082';
const port = Number(process.env.LEAN_FORMS_DEV_PORT ?? '8081');
const host = process.env.LEAN_FORMS_DEV_HOST ?? '127.0.0.1';
const prefix = '/__lean_forms__/';
const bundle = await build({
  absWorkingDir: cwd, entryPoints: ['dev/web3/host.tsx'], bundle: true,
  format: 'esm', write: false, jsx: 'automatic',
});
const native = spawn('.lake/build/bin/forms-web', ['business-partner', '--port', nativePort], {
  cwd, stdio: ['ignore', 'ignore', 'inherit'],
});
let spawnError;
native.on('error', error => { spawnError = error; });
const stop = () => native.kill();
process.on('exit', stop);
process.on('SIGINT', () => process.exit(0));
process.on('SIGTERM', () => process.exit(0));

try {
  let start;
  for (let attempt = 0; attempt < 100; attempt++) {
    if (spawnError) throw spawnError;
    if (native.exitCode !== null) throw new Error('Native form server exited.');
    try {
      const response = await fetch(`http://127.0.0.1:${nativePort}/api/form-start`);
      if (response.ok) { start = await response.text(); break; }
    } catch { /* The native server is still starting. */ }
    await setTimeout(100);
  }
  if (!start || JSON.parse(start).form !== 'business-partner') throw new Error('Could not start the business partner form.');
  const assets = new Map([
    [`${prefix}host.js`, ['text/javascript', bundle.outputFiles[0].contents]],
    [`${prefix}forms.mjs`, ['text/javascript', await readFile(new URL('../../web/dist/wasm/forms.mjs', import.meta.url))]],
    [`${prefix}forms.wasm`, ['application/wasm', await readFile(new URL('../../web/dist/wasm/forms.wasm', import.meta.url))]],
    [`${prefix}style.css`, ['text/css', await readFile(new URL('../../web/style.css', import.meta.url))]],
    [`${prefix}start`, ['application/json', start]],
    [prefix, ['text/html', `<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Business partner lookup</title><link rel="stylesheet" href="${prefix}style.css"><script src="/config.js"></script><script type="module">import { injectIntoGlobalHook } from "/@react-refresh"; injectIntoGlobalHook(window); window.$RefreshReg$ = () => {}; window.$RefreshSig$ = () => (type) => type;</script><script type="module" src="${prefix}host.js"></script></head><body><p>Development lookup. Inspecting a selection does not save changes to a document. Blocked partners are shown but can't be picked.</p><main>Loading…</main></body></html>`]],
  ]);
  const server = createServer((request, response) => {
    const path = new URL(request.url, 'http://localhost').pathname;
    const asset = request.method === 'GET' ? assets.get(path) : undefined;
    if (!asset) { response.writeHead(404).end(); return; }
    response.writeHead(200, {
      'Content-Type': asset[0], 'Cache-Control': 'no-store',
    });
    response.end(asset[1]);
  });
  server.on('error', error => { console.error(error); process.exit(1); });
  server.listen(port, host, () => console.log(`Development assets: http://${host}:${port}${prefix}\nOpen /__lean_forms__/ on the app's Vite origin after enabling its development proxy.`));
} catch (error) {
  stop();
  throw error;
}

import { copyFile, mkdir, readFile, writeFile } from 'node:fs/promises';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

const cwd = fileURLToPath(new URL('../..', import.meta.url));
const output = new URL('./dist/', import.meta.url);
const bundle = await build({
  absWorkingDir: cwd, entryPoints: ['dev/web3/host.tsx'], bundle: true,
  format: 'esm', write: false, jsx: 'automatic',
});
const { stdout: start } = await promisify(execFile)('lake', ['env', 'lean', '--run', 'dev/web3/FormStart.lean'], {
  cwd, encoding: 'utf8',
});
const wasm = await readFile(new URL('../../web/dist/wasm/forms.wasm', import.meta.url));
if (!wasm.includes(JSON.parse(start).fingerprint)) throw new Error('Rebuild the Wasm assets.');

await mkdir(output, { recursive: true });
await Promise.all([
  writeFile(new URL('start.json', output), start),
  writeFile(new URL('host.js', output), bundle.outputFiles[0].contents),
  writeFile(new URL('forms.wasm', output), wasm),
  copyFile(new URL('../../web/dist/wasm/forms.mjs', import.meta.url), new URL('forms.mjs', output)),
  copyFile(new URL('../../web/style.css', import.meta.url), new URL('style.css', output)),
  copyFile(new URL('./index.html', import.meta.url), new URL('index.html', output)),
]);

import test from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';

const bundle = await build({ entryPoints: ['dev/web3/adapter.ts'], bundle: true, write: false, format: 'esm' });
const { lookupTransport } = await import(
  `data:text/javascript;base64,${Buffer.from(bundle.outputFiles[0].contents).toString('base64')}`);
const id = '123e4567-e89b-12d3-a456-426614174000';
test('HTTP failures and network failures reach the form unchanged', async () => {
  const request = { method: 'GET', url: '/api/prediction-lookup/test', headers: {}, body: null };
  const denied = new Response('Denied', { status: 403 });
  assert.equal(await lookupTransport(async () => denied)(request), denied);
  await assert.rejects(lookupTransport(async () => { throw new Error('Offline'); })(request), /Offline/);
});

test('inspecting a selection never calls the authenticated client', async () => {
  const transport = lookupTransport(async () => { throw new Error('Unexpected backend request'); });
  const value = { documentId: id, partner: { id, displayText: 'Partner' } };
  const response = await transport({
    url: '/api/submit', method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ value }),
  });
  assert.deepEqual(await response.json(), { value });
  await assert.rejects(transport({ method: 'POST', url: '/api/delete', headers: {}, body: null }), /Unexpected/);
});

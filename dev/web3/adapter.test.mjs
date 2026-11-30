import test from 'node:test';
import assert from 'node:assert/strict';
import { build } from 'esbuild';

const bundle = await build({ entryPoints: ['dev/web3/adapter.ts'], bundle: true, write: false, format: 'esm' });
const { web3Request, lookupResults, lookupTransport } = await import(
  `data:text/javascript;base64,${Buffer.from(bundle.outputFiles[0].contents).toString('base64')}`);
const id = '123e4567-e89b-12d3-a456-426614174000';
const request = text => ({
  url: '/api/business-partners/search', method: 'POST',
  headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ documentId: id, text }),
});

test('lookup uses the document-scoped Web3 API and encodes search text', () => {
  const result = web3Request(request('A&B / C?'));
  const url = new URL(result.url, 'http://localhost');
  assert.equal(result.method, 'GET');
  assert.equal(result.body, null);
  assert.equal(url.pathname, `/api/prediction-lookup/${id}/oneunlinked/BusinessPartnerWithMetadataAndDetails/BusinessPartnerWithMetadataAndDetails/00000000-0000-0000-0000-000000000000`);
  assert.equal(url.searchParams.get('search'), 'A&B / C?');
  assert.equal(url.searchParams.get('listCount'), '20');
  assert.equal(url.searchParams.get('listStart'), '0');
  assert.equal(new URL(web3Request(request('')).url, url).searchParams.has('search'), false);
  assert.throws(() => web3Request({ ...request(''), body: '{"documentId":"bad","text":""}' }));
});

test('results mark blocked partners and preserve upstream pagination', () => {
  const otherId = '123e4567-e89b-12d3-a456-426614174001';
  assert.deepEqual(lookupResults({ HasMore: true, Values: [
    { Id: id.toUpperCase(), DisplayValue: 'Allowed', Disabled: false },
    { Id: otherId, DisplayValue: 'Blocked', Disabled: true },
  ] }), { found: [
    { reference: { id, displayText: 'Allowed' }, details: 'active' },
    { reference: { id: otherId, displayText: 'Blocked' }, details: 'blocked' },
  ], more: true });
  assert.deepEqual(lookupResults({ HasMore: false, Values: null }), { found: [], more: false });
});

test('invalid candidates and duplicate identities fail visibly', () => {
  const candidate = { Id: id, DisplayValue: 'Partner', Disabled: false };
  assert.throws(() => lookupResults({ HasMore: false, Values: [candidate, { ...candidate, Id: id.toUpperCase(), Disabled: true }] }), /repeat an id/);
  assert.throws(() => lookupResults({ HasMore: false, Values: [{ Id: id, DisplayValue: 'No disabled flag' }] }));
  assert.throws(() => lookupResults({ HasMore: false, Values: [{ ...candidate, Id: 'bad' }] }));
  assert.throws(() => lookupResults({ Values: [] }));
});

test('the authenticated transport receives GETs and successful results are decoded', async () => {
  const transport = lookupTransport(async outgoing => {
    assert.equal(outgoing.method, 'GET');
    return Response.json({ HasMore: false, Values: [{ Id: id, DisplayValue: 'Partner', Disabled: false }] });
  });
  assert.deepEqual(await (await transport(request('Partner'))).json(), {
    found: [{ reference: { id, displayText: 'Partner' }, details: 'active' }], more: false,
  });
});

test('HTTP failures and network failures reach the form unchanged', async () => {
  const denied = new Response('Denied', { status: 403 });
  assert.equal(await lookupTransport(async () => denied)(request('')), denied);
  await assert.rejects(lookupTransport(async () => { throw new Error('Offline'); })(request('')), /Offline/);
});

test('inspecting a selection never calls the authenticated client', async () => {
  const transport = lookupTransport(async () => { throw new Error('Unexpected backend request'); });
  const value = { documentId: id, partner: { id, displayText: 'Partner' } };
  const response = await transport({
    url: '/api/submit', method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ value }),
  });
  assert.deepEqual(await response.json(), { value });
  await assert.rejects(transport({ ...request(''), url: '/api/delete' }), /Unexpected/);
});

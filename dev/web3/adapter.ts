import type { HttpTransport, Wire } from '../../packages/react/src/index.js';

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const entity = 'BusinessPartnerWithMetadataAndDetails';

function object(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

export function web3Request(request: Wire.HttpEffect): Wire.HttpEffect {
  if (request.url !== '/api/business-partners/search' || request.method !== 'POST') {
    throw new Error('Unexpected business partner request.');
  }
  const input: unknown = JSON.parse(request.body ?? 'null');
  if (!object(input) || typeof input.documentId !== 'string' || !uuid.test(input.documentId) ||
      typeof input.text !== 'string') {
    throw new Error('Enter a valid document ID.');
  }
  const query = new URLSearchParams({ listStart: '0', listCount: '20' });
  if (input.text !== '') query.set('search', input.text);
  return {
    url: `/api/prediction-lookup/${input.documentId}/oneunlinked/${entity}/${entity}/00000000-0000-0000-0000-000000000000?${query}`,
    method: 'GET', headers: { 'Content-Type': 'application/json' }, body: null,
  };
}

export function lookupResults(value: unknown) {
  if (!object(value) || typeof value.HasMore !== 'boolean' ||
      !(value.Values === null || Array.isArray(value.Values))) {
    throw new Error('Invalid Web3 business partner results.');
  }
  const rows: unknown[] = value.Values ?? [];
  const keys = new Set<string>();
  const found = rows.flatMap(row => {
    if (!object(row) || typeof row.Id !== 'string' || !uuid.test(row.Id) ||
        typeof row.DisplayValue !== 'string' || typeof row.Disabled !== 'boolean') {
      throw new Error('Invalid Web3 business partner candidate.');
    }
    const id = row.Id.toLowerCase();
    if (keys.has(id)) throw new Error('Lookup results repeat an id.');
    keys.add(id);
    return [{ reference: { id, displayText: row.DisplayValue }, details: row.Disabled ? 'blocked' : 'active' }];
  });
  return { found, more: value.HasMore };
}

export function lookupTransport(authenticated: HttpTransport): HttpTransport {
  return async request => {
    if (request.url === '/api/submit' && request.method === 'POST') {
      const submission: unknown = JSON.parse(request.body ?? 'null');
      if (!object(submission) || !('value' in submission)) throw new Error('Invalid selection.');
      return Response.json({ value: submission.value });
    }
    const response = await authenticated(web3Request(request));
    if (!response.ok) return response;
    return Response.json(lookupResults(await response.json()));
  };
}

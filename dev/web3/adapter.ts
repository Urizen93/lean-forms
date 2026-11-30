import type { HttpTransport } from '../../packages/react/src/index.js';

function object(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

export function lookupTransport(authenticated: HttpTransport): HttpTransport {
  return async request => {
    if (request.url === '/api/submit' && request.method === 'POST') {
      const submission: unknown = JSON.parse(request.body ?? 'null');
      if (!object(submission) || !('value' in submission)) throw new Error('Invalid selection.');
      return Response.json({ value: submission.value });
    }
    if (request.method !== 'GET') throw new Error('Unexpected business partner request.');
    return authenticated(request);
  };
}

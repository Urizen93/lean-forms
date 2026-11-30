import { createRoot } from 'react-dom/client';
import {
  LeanForm,
  defaults,
  type FormsReact,
  type HttpTransport,
  type Wire,
} from '../../packages/react/src/index.js';

function InspectButton(props: FormsReact.Button) {
  const label = props.onClick === 'submit' ? 'Inspect selection' : props.label;
  return <defaults.Button {...props} label={label} />;
}

function transport(authenticated: HttpTransport): HttpTransport {
  return async request => {
    if (request.url === '/api/submit' && request.method === 'POST') {
      return Response.json(JSON.parse(request.body ?? 'null'));
    }
    return authenticated(request);
  };
}

const organizationPrompt = `<h1>Business partner lookup</h1>
<form>
  <label>Organization ID <input name="organization" required></label>
  <button>Open lookup</button>
</form>`;

async function main() {
  const main = document.querySelector('main');
  if (!main) throw new Error('Missing development host.');
  const organization = new URL(location.href).searchParams.get('organization');
  if (!organization) {
    main.innerHTML = organizationPrompt;
    return;
  }
  const authModule = '/src/dev/lean-forms-auth.ts';
  const { createLookupClient } = await import(/* @vite-ignore */ authModule);
  const authenticated = await createLookupClient(organization);
  const response = await fetch('/__lean_forms__/start.json');
  if (!response.ok) throw new Error('Could not load the development form.');
  const start: Wire.FormStart = await response.json();
  createRoot(main).render(<LeanForm start={start}
    moduleUrl={new URL('/__lean_forms__/forms.mjs', location.href)}
    transport={transport(authenticated)} components={{ button: InspectButton }} />);
}

main().catch(error => {
  const main = document.querySelector('main');
  if (main) main.textContent = error instanceof Error ? error.message : String(error);
});

Runs the `business-partner` lookup inside the web3 app against a real backend.

From the lean-forms repository (or any worktree of it):

    make -f dev/web3/makefile

This builds Lean, the Wasm runtime and the page, then starts the app's
`local-development` service with the page mounted under `/__lean_forms__/`.

The app checkout is the sibling `docuclerk-app-blp`, or `WEB3_APP_DIR`. It needs
`src/dev/lean-forms-auth.ts` and a `.env` with the target environment
(`VITE_LOCAL_API_TARGET`, `VITE_LOCAL_UNBOUND_TARGET`, `VITE_AUTHORITY`,
`VITE_CLIENT_ID`, `VITE_PROJECT_ID`).

Sign in at http://localhost:5173, then open
`http://localhost:5173/__lean_forms__/index.html?organization=<organization-id>`
and enter a document ID from that organization.

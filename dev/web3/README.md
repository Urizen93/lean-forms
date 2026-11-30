Build the assets from the lean-forms repository root:

    lake build && make -f wasm/makefile && node dev/web3/build.mjs

In the sibling docuclerk-app-blp checkout, use the branch with
`src/dev/lean-forms-auth.ts`. Configure the app's normal authentication and
backend environment and set `VITE_BUNDLED_DEV=disabled`. Then run:

    docker compose -f docker-compose.yaml -f ../lean-forms/dev/web3/compose.yaml up local-development --attach-dependencies --build

For a lean-forms worktree elsewhere, use its compose.yaml path and set
`LEAN_FORMS_DIST` to the absolute path of its generated dev/web3/dist directory.
Sign in at http://localhost:5173 and open
`/__lean_forms__/index.html?organization=<organization-id>`.

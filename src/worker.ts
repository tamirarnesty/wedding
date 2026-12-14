import serverEntry from "@tanstack/react-start/server-entry"

// Worker seam (Phase 1, unit 1): pass-through only so the Cloudflare
// Vite plugin can load the config. The worker-first A2 shape (static
// assets via the ASSETS binding, navigations and server functions via
// the Start handler) lands in the next unit.
export default {
  fetch: (request: Request) => serverEntry.fetch(request),
}

import serverEntry from "@tanstack/react-start/server-entry"
import { LOGIN_ASSET_PATHS } from "./login-assets.generated"

// Phase 1 serving shape A2 (DG1): run_worker_first sends every request
// here first. Navigations and server functions go through the Start
// handler (per-request rendering); static assets go through the ASSETS
// binding. No prerender-header bypass is trusted, ever.
//
// There is no session gate yet: real password auth is Phase 3. The
// build-generated LOGIN_ASSETS set below is the exact login asset list
// (entry chunk, login chunk, CSS from the prerendered shell) that
// Phase 3 will use as the unauthenticated allowlist roots. Hashes are
// generated at build time by scripts/generate-login-assets.mjs and
// must never be hardcoded here.
type Env = {
  ASSETS?: {
    fetch: (request: Request) => Promise<Response>
  }
}

const LOGIN_ASSETS = new Set<string>(LOGIN_ASSET_PATHS)
const ASSET_PREFIXES = ["/assets/", "/photos/"]
const ASSET_FILES = new Set([
  "/_shell.html",
  "/favicon.ico",
  "/robots.txt",
  "/manifest.json",
])

const fetchWithNoindex = async (request: Request, env: Env) => {
  const { pathname } = new URL(request.url)
  const isAsset =
    ASSET_FILES.has(pathname) ||
    LOGIN_ASSETS.has(pathname) ||
    ASSET_PREFIXES.some((prefix) => pathname.startsWith(prefix))

  const upstream = async () => {
    if (isAsset && env?.ASSETS) {
      return env.ASSETS.fetch(request)
    }
    return serverEntry.fetch(request)
  }

  const response = await upstream()
  const headers = new Headers(response.headers)
  headers.set("X-Robots-Tag", "noindex, nofollow")
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  })
}

export default {
  fetch: fetchWithNoindex,
}

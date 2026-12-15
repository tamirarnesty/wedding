import serverEntry from "@tanstack/react-start/server-entry"

// Phase 1 serving shape A2 (DG1): run_worker_first sends every request
// here first. Navigations and server functions go through the Start
// handler (per-request rendering); static assets go through the ASSETS
// binding. No prerender-header bypass is trusted, ever.
//
// There is no session gate yet: real password auth is Phase 3.
const ASSET_PREFIXES = ["/assets/", "/photos/"]
const ASSET_FILES = new Set([
  "/_shell.html",
  "/favicon.ico",
  "/robots.txt",
])

const fetchWithNoindex = async (request: Request, env: Env) => {
  const { pathname } = new URL(request.url)
  const isAsset =
    ASSET_FILES.has(pathname) ||
    ASSET_PREFIXES.some((prefix) => pathname.startsWith(prefix))

  const res = isAsset
    ? await env.ASSETS.fetch(request)
    : await serverEntry.fetch(request)
  const response = new Response(res.body, res)
  response.headers.set("X-Robots-Tag", "noindex, nofollow")
  if (pathname.startsWith("/assets/")) {
    response.headers.set(
      "Cache-Control",
      "public, max-age=31536000, immutable",
    )
  }
  return response
}

export default {
  fetch: fetchWithNoindex,
} satisfies ExportedHandler<Env>

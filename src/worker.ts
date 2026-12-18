import serverEntry from "@tanstack/react-start/server-entry"
import { cookieMaxAge, cookieName } from "./paraglide/runtime.js"
import { paraglideMiddleware } from "./paraglide/server.js"

// Phase 1 serving shape A2 (DG1): run_worker_first sends every request
// here first. Navigations and server functions go through the Start
// handler (per-request rendering); static assets go through the ASSETS
// binding. No prerender-header bypass is trusted, ever.
//
// There is no session gate yet: real password auth is Phase 3.
const ASSET_PREFIXES = ["/assets/", "/photos/"]
const ASSET_FILES = new Set(["/_shell.html", "/favicon.ico", "/robots.txt"])

const withNoindex = (res: Response, pathname: string) => {
  const response = new Response(res.body, res)
  response.headers.set("X-Robots-Tag", "noindex, nofollow")
  if (pathname.startsWith("/assets/")) {
    response.headers.set("Cache-Control", "public, max-age=31536000, immutable")
  }
  return response
}

const fetchWithNoindex = async (request: Request, env: Env) => {
  const { pathname } = new URL(request.url)
  const isAsset =
    ASSET_FILES.has(pathname) ||
    ASSET_PREFIXES.some((prefix) => pathname.startsWith(prefix))

  if (isAsset) {
    return withNoindex(await env.ASSETS.fetch(request), pathname)
  }

  return paraglideMiddleware(request, async ({ locale }) => {
    const response = withNoindex(await serverEntry.fetch(request), pathname)
    // Cookie is first in the locale strategy. Write it on HTML document
    // responses only, so hydration matches Accept-Language on first visit
    // without rewriting the cookie on server function responses.
    if (response.headers.get("content-type")?.includes("text/html")) {
      const secure =
        new URL(request.url).protocol === "https:" ? "; Secure" : ""
      response.headers.append(
        "Set-Cookie",
        `${cookieName}=${locale}; Path=/; Max-Age=${String(cookieMaxAge)}; SameSite=Lax${secure}`
      )
    }
    return response
  })
}

export default {
  fetch: fetchWithNoindex,
} satisfies ExportedHandler<Env>

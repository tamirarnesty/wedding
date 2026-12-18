import serverEntry from "@tanstack/react-start/server-entry"
import { LOGIN_ASSET_PATHS } from "./login-assets.generated.ts"
import { cookieMaxAge, cookieName } from "./paraglide/runtime.js"
import { paraglideMiddleware } from "./paraglide/server.js"

// Worker is the only security boundary. Unauthenticated HTML 302s to
// /login. Invitation JS (`routes-*.js`) and photos 401. Login assets
// come from the generated allowlist plus `/assets/*.woff2`.

const PUBLIC_FILES = new Set(["/robots.txt", "/favicon.ico"])
const LOGIN_ASSETS = new Set(LOGIN_ASSET_PATHS)

const withNoindex = (res: Response, cacheAsset = false) => {
  const response = new Response(res.body, res)
  response.headers.set("X-Robots-Tag", "noindex, nofollow")
  if (cacheAsset) {
    response.headers.set("Cache-Control", "public, max-age=31536000, immutable")
  }
  return response
}

const isLoginDocument = (pathname: string) =>
  pathname === "/login" || pathname === "/login/"

const isAllowlistedAsset = (pathname: string) =>
  PUBLIC_FILES.has(pathname) ||
  LOGIN_ASSETS.has(pathname) ||
  (pathname.startsWith("/assets/") && pathname.endsWith(".woff2"))

const isDocumentGet = (method: string) => method === "GET" || method === "HEAD"

const unauthorized = () =>
  withNoindex(new Response("Unauthorized", { status: 401 }))

const redirectToLogin = () =>
  withNoindex(
    new Response(null, {
      status: 302,
      headers: { Location: "/login" },
    })
  )

const fetchStart = async (request: Request) => {
  return paraglideMiddleware(request, async ({ locale }) => {
    const response = withNoindex(await serverEntry.fetch(request))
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

const fetchWithGate = async (request: Request, env: Env) => {
  const { pathname } = new URL(request.url)

  if (isLoginDocument(pathname) && isDocumentGet(request.method)) {
    return fetchStart(request)
  }

  if (isAllowlistedAsset(pathname)) {
    return withNoindex(
      await env.ASSETS.fetch(request),
      pathname.startsWith("/assets/")
    )
  }

  if (
    isDocumentGet(request.method) &&
    !pathname.startsWith("/assets/") &&
    !pathname.startsWith("/photos/")
  ) {
    return redirectToLogin()
  }

  return unauthorized()
}

export default {
  fetch: fetchWithGate,
} satisfies ExportedHandler<Env>

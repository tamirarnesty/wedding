import serverEntry from "@tanstack/react-start/server-entry"
import { LOGIN_ASSET_PATHS } from "./login-assets.generated.ts"
import { cookieMaxAge, cookieName } from "./paraglide/runtime.js"
import { paraglideMiddleware } from "./paraglide/server.js"
import { passwordsMatch } from "./server/password.ts"
import {
  clearSessionCookieHeader,
  readSessionCookie,
  sessionCookieHeader,
  shouldRenew,
  signSession,
  verifySession,
} from "./server/session.ts"
import { verifyTurnstile } from "./server/turnstile.ts"

export { LoginCounter } from "./server/login-counter.ts"

const PUBLIC_FILES = new Set(["/robots.txt", "/favicon.ico"])
const LOGIN_ASSETS = new Set(LOGIN_ASSET_PATHS)

const withNoindex = (res: Response, cacheAsset = false) => {
  const response = new Response(res.body, res)
  response.headers.set("X-Robots-Tag", "noindex, nofollow")
  response.headers.set(
    "Cache-Control",
    cacheAsset ? "public, max-age=31536000, immutable" : "no-store"
  )
  return response
}

const jsonResponse = (status: number, body: unknown, cookie?: string) => {
  const headers = new Headers({
    "Content-Type": "application/json",
    "X-Robots-Tag": "noindex, nofollow",
    "Cache-Control": "no-store",
  })
  if (cookie) {
    headers.set("Set-Cookie", cookie)
  }
  return new Response(JSON.stringify(body), { status, headers })
}

const isLoginDocument = (pathname: string) =>
  pathname === "/login" || pathname === "/login/"

const isAllowlistedAsset = (pathname: string) =>
  PUBLIC_FILES.has(pathname) ||
  LOGIN_ASSETS.has(pathname) ||
  (pathname.startsWith("/assets/") && pathname.endsWith(".woff2"))

const isDocumentGet = (method: string) => method === "GET" || method === "HEAD"

const isStaticAsset = (pathname: string) =>
  pathname.startsWith("/assets/") ||
  pathname.startsWith("/photos/") ||
  pathname === "/_shell.html" ||
  PUBLIC_FILES.has(pathname)

const unauthorized = () =>
  withNoindex(new Response("Unauthorized", { status: 401 }))

const redirectToLogin = () =>
  withNoindex(
    new Response(null, {
      status: 302,
      headers: { Location: "/login" },
    })
  )

const isSameOrigin = (request: Request) => {
  const url = new URL(request.url)
  const origin = request.headers.get("Origin")
  if (origin) {
    return origin === url.origin
  }
  const site = request.headers.get("Sec-Fetch-Site")
  return site === "same-origin" || site === "none"
}

const hexSha256 = async (value: string) => {
  const digest = new Uint8Array(
    await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value))
  )
  return Array.from(digest, (byte) => byte.toString(16).padStart(2, "0")).join(
    ""
  )
}

const readLoginBody = async (request: Request) => {
  const ctype = request.headers.get("Content-Type") ?? ""
  if (ctype.includes("application/json")) {
    const json: unknown = await request.json()
    if (!json || typeof json !== "object") {
      return { password: "", token: "" }
    }
    const record = json as Record<string, unknown>
    const password = typeof record.password === "string" ? record.password : ""
    const token = typeof record.token === "string" ? record.token : ""
    return { password, token }
  }
  const form = await request.formData()
  const passwordValue = form.get("password")
  const tokenValue = form.get("cf-turnstile-response")
  return {
    password: typeof passwordValue === "string" ? passwordValue : "",
    token: typeof tokenValue === "string" ? tokenValue : "",
  }
}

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

const handleLogin = async (request: Request, env: Env) => {
  if (!isSameOrigin(request)) {
    return jsonResponse(403, { ok: false })
  }
  if (!env.SITE_PASSWORD || !env.SESSION_SECRET) {
    return jsonResponse(401, { ok: false })
  }
  const { password, token } = await readLoginBody(request)
  const ip = request.headers.get("CF-Connecting-IP")
  const turnstileOk = await verifyTurnstile(token, env.TURNSTILE_SECRET, ip)
  if (!turnstileOk) {
    return jsonResponse(401, { ok: false })
  }
  if (!ip) {
    return jsonResponse(401, { ok: false })
  }
  const passwordOk = await passwordsMatch(password, env.SITE_PASSWORD)
  const counter = env.LOGIN_COUNTER.get(
    env.LOGIN_COUNTER.idFromName(await hexSha256(ip))
  )
  const { allowed, locked } = await counter.attempt(passwordOk)
  if (!allowed) {
    return jsonResponse(401, { ok: false, locked })
  }
  const cookie = sessionCookieHeader(await signSession(env.SESSION_SECRET))
  return jsonResponse(200, { ok: true }, cookie)
}

const handleLogout = (request: Request) => {
  if (!isSameOrigin(request)) {
    return jsonResponse(403, { ok: false })
  }
  return jsonResponse(200, { ok: true }, clearSessionCookieHeader())
}

const fetchAuthenticated = async (
  request: Request,
  env: Env,
  pathname: string,
  payload: { iat: number }
) => {
  const response = isStaticAsset(pathname)
    ? withNoindex(await env.ASSETS.fetch(request), isAllowlistedAsset(pathname))
    : await fetchStart(request)
  if (
    shouldRenew(payload) &&
    response.headers.get("content-type")?.includes("text/html")
  ) {
    const renewed = new Response(response.body, response)
    renewed.headers.append(
      "Set-Cookie",
      sessionCookieHeader(await signSession(env.SESSION_SECRET))
    )
    return renewed
  }
  return response
}

const fetchWithGate = async (request: Request, env: Env) => {
  const { pathname } = new URL(request.url)

  if (pathname === "/login" && request.method === "POST") {
    return handleLogin(request, env)
  }
  if (pathname === "/logout" && request.method === "POST") {
    return handleLogout(request)
  }

  if (isLoginDocument(pathname) && isDocumentGet(request.method)) {
    return fetchStart(request)
  }

  if (isAllowlistedAsset(pathname)) {
    return withNoindex(
      await env.ASSETS.fetch(request),
      pathname.startsWith("/assets/")
    )
  }

  const session = await verifySession(
    readSessionCookie(request),
    env.SESSION_SECRET
  )
  if (!session.ok) {
    if (
      isDocumentGet(request.method) &&
      !pathname.startsWith("/assets/") &&
      !pathname.startsWith("/photos/")
    ) {
      return redirectToLogin()
    }
    return unauthorized()
  }

  return fetchAuthenticated(request, env, pathname, session.payload)
}

export default {
  fetch: fetchWithGate,
} satisfies ExportedHandler<Env>

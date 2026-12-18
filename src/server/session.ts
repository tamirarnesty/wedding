export type SessionPayload = {
  v: 1
  iat: number
  exp: number
}

export type Session =
  | { ok: true; payload: SessionPayload }
  | { ok: false; reason: "missing" | "tampered" | "expired" }

export const COOKIE_NAME = "__Host-session"
export const SESSION_TTL_MS = 30 * 24 * 60 * 60 * 1000
export const SESSION_RENEW_MS = SESSION_TTL_MS / 2

const encoder = new TextEncoder()
const decoder = new TextDecoder()

const bytesToBase64Url = (bytes: Uint8Array) => {
  let binary = ""
  for (const byte of bytes) {
    binary += String.fromCharCode(byte)
  }
  return btoa(binary)
    .replaceAll("+", "-")
    .replaceAll("/", "_")
    .replaceAll("=", "")
}

const base64UrlToBytes = (value: string) => {
  const padded = value.replaceAll("-", "+").replaceAll("_", "/")
  const pad = padded.length % 4 === 0 ? "" : "=".repeat(4 - (padded.length % 4))
  try {
    const binary = atob(padded + pad)
    const bytes = new Uint8Array(binary.length)
    for (let i = 0; i < binary.length; i += 1) {
      bytes[i] = binary.charCodeAt(i)
    }
    return bytes
  } catch {
    return null
  }
}

type SubtleWithTiming = SubtleCrypto & {
  timingSafeEqual?: (a: BufferSource, b: BufferSource) => boolean
}

const timingSafeEqualBytes = async (
  left: Uint8Array,
  right: Uint8Array
): Promise<boolean> => {
  const subtle = crypto.subtle as SubtleWithTiming
  if (typeof subtle.timingSafeEqual === "function") {
    return subtle.timingSafeEqual(
      left.buffer as ArrayBuffer,
      right.buffer as ArrayBuffer
    )
  }
  const { timingSafeEqual } = await import("node:crypto")
  return timingSafeEqual(left, right)
}

const hmacKey = async (secret: string) =>
  crypto.subtle.importKey(
    "raw",
    encoder.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"]
  )

const digestPassword = async (value: string) =>
  new Uint8Array(await crypto.subtle.digest("SHA-256", encoder.encode(value)))

export const passwordsMatch = async (candidate: string, secret: string) => {
  const [left, right] = await Promise.all([
    digestPassword(candidate),
    digestPassword(secret),
  ])
  return timingSafeEqualBytes(left, right)
}

export const signSession = async (secret: string, now = Date.now()) => {
  const payload: SessionPayload = {
    v: 1,
    iat: now,
    exp: now + SESSION_TTL_MS,
  }
  const body = encoder.encode(JSON.stringify(payload))
  const mac = new Uint8Array(
    await crypto.subtle.sign("HMAC", await hmacKey(secret), body)
  )
  return `${bytesToBase64Url(body)}.${bytesToBase64Url(mac)}`
}

export const verifySession = async (
  token: string | undefined,
  secret: string,
  now = Date.now()
): Promise<Session> => {
  if (!token) {
    return { ok: false, reason: "missing" }
  }
  const [bodyPart, macPart] = token.split(".")
  if (!bodyPart || !macPart) {
    return { ok: false, reason: "tampered" }
  }
  const body = base64UrlToBytes(bodyPart)
  const mac = base64UrlToBytes(macPart)
  if (!body || !mac) {
    return { ok: false, reason: "tampered" }
  }
  const expected = new Uint8Array(
    await crypto.subtle.sign("HMAC", await hmacKey(secret), body)
  )
  if (
    expected.byteLength !== mac.byteLength ||
    !(await timingSafeEqualBytes(mac, expected))
  ) {
    return { ok: false, reason: "tampered" }
  }
  let parsed: unknown
  try {
    parsed = JSON.parse(decoder.decode(body)) as unknown
  } catch {
    return { ok: false, reason: "tampered" }
  }
  if (
    !parsed ||
    typeof parsed !== "object" ||
    !("v" in parsed) ||
    !("iat" in parsed) ||
    !("exp" in parsed) ||
    parsed.v !== 1 ||
    typeof parsed.iat !== "number" ||
    typeof parsed.exp !== "number"
  ) {
    return { ok: false, reason: "tampered" }
  }
  const payload: SessionPayload = {
    v: 1,
    iat: parsed.iat,
    exp: parsed.exp,
  }
  if (payload.exp <= now) {
    return { ok: false, reason: "expired" }
  }
  return { ok: true, payload }
}

export const readSessionCookie = (request: Request) => {
  const header = request.headers.get("Cookie")
  if (!header) {
    return undefined
  }
  for (const part of header.split(";")) {
    const [name, ...rest] = part.trim().split("=")
    if (name === COOKIE_NAME) {
      return rest.join("=")
    }
  }
  return undefined
}

export const sessionCookieHeader = (token: string) =>
  `${COOKIE_NAME}=${token}; Secure; Path=/; HttpOnly; SameSite=Strict; Max-Age=${String(SESSION_TTL_MS / 1000)}`

export const clearSessionCookieHeader = () =>
  `${COOKIE_NAME}=; Secure; Path=/; HttpOnly; SameSite=Strict; Max-Age=0`

export const shouldRenew = (payload: SessionPayload, now = Date.now()) =>
  now - payload.iat >= SESSION_RENEW_MS

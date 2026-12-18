const encoder = new TextEncoder()

const subtle = crypto.subtle as SubtleCrypto & {
  timingSafeEqual: (
    a: ArrayBuffer | ArrayBufferView,
    b: ArrayBuffer | ArrayBufferView
  ) => boolean
}

export const timingSafeEqualBytes = (left: Uint8Array, right: Uint8Array) => {
  if (left.byteLength !== right.byteLength) {
    return false
  }
  return subtle.timingSafeEqual(left, right)
}

const digestPassword = async (value: string) =>
  new Uint8Array(await crypto.subtle.digest("SHA-256", encoder.encode(value)))

export const passwordsMatch = async (candidate: string, secret: string) => {
  if (candidate.length === 0 || secret.length === 0) {
    return false
  }
  const [left, right] = await Promise.all([
    digestPassword(candidate),
    digestPassword(secret),
  ])
  return timingSafeEqualBytes(left, right)
}

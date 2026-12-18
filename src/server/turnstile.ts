export const verifyTurnstile = async (
  token: string,
  secret: string,
  ip: string | null
) => {
  if (!token) {
    return false
  }
  const body = new URLSearchParams({
    secret,
    response: token,
  })
  if (ip) {
    body.set("remoteip", ip)
  }
  const response = await fetch(
    "https://challenges.cloudflare.com/turnstile/v0/siteverify",
    { method: "POST", body }
  )
  if (!response.ok) {
    return false
  }
  const json: unknown = await response.json()
  return (
    typeof json === "object" &&
    json !== null &&
    "success" in json &&
    json.success === true
  )
}

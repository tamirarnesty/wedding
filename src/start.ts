import { createCsrfMiddleware, createStart } from "@tanstack/react-start"

// Explicit CSRF middleware (build plan: re-added explicitly in
// src/start.ts). It validates every non-GET/HEAD request: Sec-Fetch-Site
// must be same-origin, else Origin/Referer must match the request
// origin. The secret-free ping is POST, so it is covered.
const csrfMiddleware = createCsrfMiddleware({
  filter: ({ request }) =>
    request.method !== "GET" && request.method !== "HEAD",
})

export const startInstance = createStart(() => ({
  requestMiddleware: [csrfMiddleware],
}))

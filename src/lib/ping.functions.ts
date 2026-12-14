import { createServerFn } from "@tanstack/react-start"

// Secret-free server-function ping proving the server boundary.
// POST so the explicit CSRF request middleware in src/start.ts covers it.
export const pingServer = createServerFn({ method: "POST" })
  .validator((data: { message: string }) => data)
  .handler(async ({ data }) => {
    return {
      ok: true,
      echo: data.message,
      at: new Date().toISOString(),
    }
  })

import { createServerFn } from "@tanstack/react-start"

export const pingServer = createServerFn({ method: "POST" })
  .validator((data: { message: string }) => data)
  .handler(async ({ data }) => {
    return {
      ok: true,
      echo: data.message,
      at: new Date().toISOString(),
    }
  })

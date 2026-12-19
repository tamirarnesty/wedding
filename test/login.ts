import { readFileSync } from "node:fs"
import type { Page } from "@playwright/test"

const unquoteDotenvValue = (raw: string) => {
  const trimmed = raw.trim()
  const quote = trimmed[0]
  if (quote === '"' || quote === "'") {
    const end = trimmed.indexOf(quote, 1)
    if (end > 0) {
      return trimmed.slice(1, end)
    }
  }
  const comment = trimmed.search(/\s+#/)
  return comment === -1 ? trimmed : trimmed.slice(0, comment).trimEnd()
}

const configuredPassword = () => {
  if (process.env.SITE_PASSWORD) {
    return process.env.SITE_PASSWORD
  }
  try {
    const line = readFileSync(".dev.vars", "utf8")
      .split("\n")
      .find((row) => row.startsWith("SITE_PASSWORD="))
    if (!line) {
      return "secret"
    }
    return unquoteDotenvValue(line.slice("SITE_PASSWORD=".length)) || "secret"
  } catch {
    return "secret"
  }
}

const password = configuredPassword()

const login = async (page: Page) => {
  await page.goto("/login")
  await page.waitForLoadState("load")
  await page.locator('input[name="password"]').fill(password)
  await page.waitForFunction(() => {
    const input = document.querySelector('input[name="cf-turnstile-response"]')
    return input instanceof HTMLInputElement && input.value.length > 0
  })
  await page.locator("form").getByRole("button").click()
  await page.waitForURL("/")
  await page.waitForLoadState("load")
}

export { login }

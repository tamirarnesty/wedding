import type { Page } from "@playwright/test"

const password = "secret"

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

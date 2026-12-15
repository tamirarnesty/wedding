import { expect, test } from "@playwright/test"
import type { Page } from "@playwright/test"

const gotoHome = async (page: Page) => {
  await page.goto("/")
  await page.waitForLoadState("load")
}

test("draft restores after reload and submit clears it", async ({ page }) => {
  await gotoHome(page)
  await page.getByLabel("Your name").fill("Emily")
  await page.getByLabel("A note").fill("Vegetarian")
  await page.reload()
  await page.waitForLoadState("load")
  await expect(page.getByLabel("Your name")).toHaveValue("Emily")
  await expect(page.getByLabel("A note")).toHaveValue("Vegetarian")
  await page.getByRole("button", { name: "Send RSVP" }).click()
  await expect(page.getByText("Draft cleared.")).toBeVisible()
  await expect(page.getByLabel("Your name")).toHaveValue("")
  await page.reload()
  await page.waitForLoadState("load")
  await expect(page.getByLabel("Your name")).toHaveValue("")
})

test("draft survives locale switch reload", async ({ browser }) => {
  const context = await browser.newContext({ locale: "he-IL" })
  const page = await context.newPage()
  await gotoHome(page)
  await expect(page.locator("html")).toHaveAttribute("lang", "he")
  await expect(page.locator("html")).toHaveAttribute("dir", "rtl")
  await page.getByLabel("השם שלך").fill("Tamir")
  await page.getByRole("button", { name: "English" }).click()
  await expect(page.locator("html")).toHaveAttribute("lang", "en")
  await page.waitForLoadState("load")
  await expect(page.getByLabel("Your name")).toHaveValue("Tamir")
  await context.close()
})

test("hebrew cookie beats english browser language", async ({ browser }) => {
  const context = await browser.newContext({ locale: "en-US" })
  const page = await context.newPage()
  await gotoHome(page)
  await context.addCookies([
    {
      name: "PARAGLIDE_LOCALE",
      value: "he",
      url: new URL(page.url()).origin,
    },
  ])
  await page.reload()
  await page.waitForLoadState("load")
  await expect(page.locator("html")).toHaveAttribute("lang", "he")
  await expect(page.locator("html")).toHaveAttribute("dir", "rtl")
  await context.close()
})

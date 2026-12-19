import { expect, test } from "@playwright/test"
import { login } from "./login"

test("cold / redirects to /login and does not request invitation JS", async ({
  page,
}) => {
  const invitationJs: string[] = []
  page.on("request", (request) => {
    if (/\/assets\/routes-.*\.js/.test(request.url())) {
      invitationJs.push(request.url())
    }
  })
  await page.goto("/")
  await page.waitForLoadState("load")
  await expect(page).toHaveURL(/\/login\/?$/)
  await expect(page.getByRole("heading", { name: "Welcome" })).toBeVisible()
  expect(invitationJs).toEqual([])
})

test("login Hebrew is RTL", async ({ browser }) => {
  const context = await browser.newContext({ locale: "he-IL" })
  const page = await context.newPage()
  await page.goto("/login")
  await page.waitForLoadState("load")
  await expect(page.locator("html")).toHaveAttribute("lang", "he")
  await expect(page.locator("html")).toHaveAttribute("dir", "rtl")
  await expect(
    page.getByRole("heading", { name: "ברוכים הבאים" })
  ).toBeVisible()
  await context.close()
})

test("password unlocks the invitation and logout returns to /login", async ({
  page,
}) => {
  await login(page)
  await expect(
    page.getByRole("heading", { name: "We're getting married" })
  ).toBeVisible()
  await page.reload()
  await page.waitForLoadState("load")
  await expect(
    page.getByRole("heading", { name: "We're getting married" })
  ).toBeVisible()
  await page.getByRole("button", { name: "Log out" }).click()
  await page.waitForURL(/\/login\/?$/)
  await expect(page.getByRole("heading", { name: "Welcome" })).toBeVisible()
  await page.goto("/")
  await page.waitForLoadState("load")
  await expect(page).toHaveURL(/\/login\/?$/)
  await expect(page.getByRole("heading", { name: "Welcome" })).toBeVisible()
})

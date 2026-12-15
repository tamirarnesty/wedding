import { defineConfig } from "@playwright/test"

const baseURL = process.env.PW_BASE_URL ?? "http://127.0.0.1:8796"

export default defineConfig({
  testDir: "./test",
  workers: 1,
  use: {
    baseURL,
  },
})

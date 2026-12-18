import { defineConfig } from "@inlang/paraglide-js"

export default defineConfig({
  outdir: "./src/paraglide",
  strategy: ["cookie", "preferredLanguage", "baseLocale"],
  cookieName: "PARAGLIDE_LOCALE",
  emitTsDeclarations: true,
})

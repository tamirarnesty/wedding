import { defineConfig } from "vite"
import { cloudflare } from "@cloudflare/vite-plugin"
import { tanstackStart } from "@tanstack/react-start/plugin/vite"
import viteReact from "@vitejs/plugin-react"
import tailwindcss from "@tailwindcss/vite"
import { paraglideVitePlugin } from "@inlang/paraglide-js"

// Plugin order per build plan: Cloudflare first, then TanStack Start,
// then React. Paraglide compiles messages after Cloudflare so the
// Worker-first plugin stays first.
const config = defineConfig({
  resolve: { tsconfigPaths: true },
  plugins: [
    cloudflare({ viteEnvironment: { name: "ssr" } }),
    paraglideVitePlugin({
      project: "./project.inlang",
      outdir: "./src/paraglide",
    }),
    tanstackStart({
      spa: {
        enabled: true,
        maskPath: "/login",
      },
    }),
    viteReact(),
    tailwindcss(),
  ],
})

export default config

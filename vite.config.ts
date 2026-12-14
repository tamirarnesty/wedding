import { defineConfig } from "vite"
import { cloudflare } from "@cloudflare/vite-plugin"
import { tanstackStart } from "@tanstack/react-start/plugin/vite"
import viteReact from "@vitejs/plugin-react"
import tailwindcss from "@tailwindcss/vite"

// Plugin order per build plan: Cloudflare first, then TanStack Start,
// then React. The devtools Vite plugin is dropped here (it must be
// first and cannot coexist with that order); the devtools panel and
// its dependencies are removed with the private-posture unit.
const config = defineConfig({
  resolve: { tsconfigPaths: true },
  plugins: [
    cloudflare({ viteEnvironment: { name: "ssr" } }),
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

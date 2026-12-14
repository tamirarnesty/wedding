// Required by @cloudflare/vite-plugin 2.x: the plugin does not read
// wrangler.jsonc for Vite dev/build/preview and errors if it finds
// wrangler.jsonc without this file. This mirrors wrangler.jsonc so the
// Vite plugin and the Wrangler CLI see the same worker-first shape.
// The ASSETS env binding is explicit: with runWorkerFirst the Worker
// fetches static assets itself via env.ASSETS (see src/worker.ts).
export default {
  worker: {
    name: "wedding",
    compatibilityDate: "2025-09-02",
    compatibilityFlags: ["nodejs_compat"],
    entrypoint: "./src/worker.ts",
    assets: {
      runWorkerFirst: true,
    },
    env: {
      ASSETS: { type: "assets" },
    },
  },
}

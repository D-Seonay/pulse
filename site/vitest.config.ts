import path from "node:path";
import react from "@vitejs/plugin-react";
import { defineConfig } from "vitest/config";

export default defineConfig({
  plugins: [react()],
  resolve: {
    alias: { "@": path.resolve(import.meta.dirname, "src") },
  },
  test: {
    environment: "jsdom",
    setupFiles: ["./vitest.setup.ts"],
    exclude: ["e2e/**", "node_modules/**", ".next/**"],
    // Generous timeouts: on a loaded machine or a CI runner, rendering a whole page under jsdom exceeds
    // the default 5 s without anything being broken.
    testTimeout: 30_000,
    hookTimeout: 60_000,
  },
});

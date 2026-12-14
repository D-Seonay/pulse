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
    // Des délais larges : sur une machine chargée ou un runner de CI, le rendu d'une page entière sous jsdom dépasse
    // les 5 s par défaut sans que rien soit cassé.
    testTimeout: 30_000,
    hookTimeout: 60_000,
  },
});

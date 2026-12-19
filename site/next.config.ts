import path from "node:path";
import type { NextConfig } from "next";
import { assertPublishable, CONTACT_EMAIL, PUBLIC_PAGE_REDIRECTS } from "./src/lib/config";
import { listEnglishScreens } from "./src/lib/english-screens";
import { securityHeaders } from "./src/lib/security-headers";

// Fait échouer le build de production Vercel tant que CONTACT_EMAIL est vide.
assertPublishable(process.env, CONTACT_EMAIL);

const nextConfig: NextConfig = {
  cacheComponents: true,
  env: {
    // Les captures anglaises déjà posées dans public/screens/en/ : la page anglaise les montre à la place des
    // françaises (src/lib/screens.ts).
    PULSE_EN_SCREENS: listEnglishScreens(path.join(process.cwd(), "public")).join(","),
  },
  experimental: {
    // Une mise en page racine par langue (app/(fr), app/(en)) : la page 404 est globale, avec son propre document.
    globalNotFound: true,
  },
  images: {
    // AVIF first: the raw captures are big, and the hero loads three of them.
    formats: ["image/avif", "image/webp"],
  },
  partialPrefetching: true,
  poweredByHeader: false,
  async headers() {
    return [{ source: "/:path*", headers: securityHeaders({ dev: process.env.NODE_ENV === "development" }) }];
  },
  // pulserecovery.app/confidentialite et /support, et /en/privacy et /en/support pour leur version anglaise : les
  // adresses que l'app, la fiche App Store et le site connaissent.
  async redirects() {
    return PUBLIC_PAGE_REDIRECTS.map((redirect) => ({ ...redirect, permanent: false }));
  },
  turbopack: {
    rules: {
      "*.css": {
        loaders: ["@tailwindcss/turbopack"],
        as: "*.css",
      },
    },
  },
};

export default nextConfig;

import path from "node:path";
import type { NextConfig } from "next";
import { assertPublishable, CONTACT_EMAIL, PUBLIC_PAGE_REDIRECTS } from "./src/lib/config";
import { listEnglishScreens } from "./src/lib/english-screens";
import { securityHeaders } from "./src/lib/security-headers";

// Fails the Vercel production build as long as CONTACT_EMAIL is empty.
assertPublishable(process.env, CONTACT_EMAIL);

const nextConfig: NextConfig = {
  cacheComponents: true,
  env: {
    // The English captures already placed in public/screens/en/: the English page shows them instead of the French
    // ones (src/lib/screens.ts).
    PULSE_EN_SCREENS: listEnglishScreens(path.join(process.cwd(), "public")).join(","),
  },
  experimental: {
    // One root layout per language (app/(fr), app/(en)): the 404 page is global, with its own document.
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
  // pulserecovery.app/confidentialite and /support, and /en/privacy and /en/support for their English version: the
  // URLs that the app, the App Store listing and the site know.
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

import { NextResponse, type NextRequest } from "next/server";
import { GUIDE_SLUGS } from "./guides/slugs";

/**
 * An unknown guide URL answers 404. With Cache Components, a guide's page is prerendered and an unknown slug
 * only triggers notFound() while streaming, after a 200 status: so the proxy sends these URLs to a
 * route that does not exist, served by the global 404 page with its real status.
 */
export function proxy(request: NextRequest) {
  const { pathname } = request.nextUrl;
  const english = pathname.startsWith("/en/");
  const slug = pathname.slice(english ? "/en/guides/".length : "/guides/".length).replace(/\/$/, "");
  if (GUIDE_SLUGS[english ? "en" : "fr"].includes(slug)) return NextResponse.next();
  // The share image of the guides page (app/(fr)/guides/opengraph-image.tsx), served next to the guides.
  if (/^opengraph-image(-[a-z0-9]+)?$/.test(slug)) return NextResponse.next();
  return NextResponse.rewrite(new URL("/_guide-introuvable", request.url));
}

export const config = { matcher: ["/guides/:slug", "/en/guides/:slug"] };

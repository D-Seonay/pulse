import { NextResponse, type NextRequest } from "next/server";
import { GUIDE_SLUGS } from "./guides/slugs";

/**
 * Une adresse de guide inconnue répond 404. Avec Cache Components, la page d'un guide est prérendue et un slug inconnu
 * ne déclenche notFound() qu'en cours de streaming, après un statut 200 : le proxy renvoie donc ces adresses vers une
 * route qui n'existe pas, servie par la page 404 globale avec son vrai statut.
 */
export function proxy(request: NextRequest) {
  const { pathname } = request.nextUrl;
  const english = pathname.startsWith("/en/");
  const slug = pathname.slice(english ? "/en/guides/".length : "/guides/".length).replace(/\/$/, "");
  if (GUIDE_SLUGS[english ? "en" : "fr"].includes(slug)) return NextResponse.next();
  // L'image de partage de la page des guides (app/(fr)/guides/opengraph-image.tsx), servie à côté des guides.
  if (/^opengraph-image(-[a-z0-9]+)?$/.test(slug)) return NextResponse.next();
  return NextResponse.rewrite(new URL("/_guide-introuvable", request.url));
}

export const config = { matcher: ["/guides/:slug", "/en/guides/:slug"] };

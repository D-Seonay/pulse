import { NextResponse, type NextRequest } from "next/server";
import { GUIDE_SLUGS } from "./guides/slugs";

/**
 * Une adresse de guide inconnue répond 404. Avec Cache Components, la page d'un guide est prérendue et un slug inconnu
 * ne déclenche notFound() qu'en cours de streaming, après un statut 200 : le proxy renvoie donc ces adresses vers une
 * route qui n'existe pas, servie par la page 404 globale avec son vrai statut.
 */
export function proxy(request: NextRequest) {
  const slug = request.nextUrl.pathname.slice("/guides/".length).replace(/\/$/, "");
  if (GUIDE_SLUGS.includes(slug)) return NextResponse.next();
  return NextResponse.rewrite(new URL("/_guide-introuvable", request.url));
}

export const config = { matcher: "/guides/:slug" };

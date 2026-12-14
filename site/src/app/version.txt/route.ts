/**
 * Le commit servi en production, en texte brut. Le workflow IndexNow (.github/workflows/indexnow.yml) attend que cette
 * adresse donne le commit qu'il vient de recevoir avant d'annoncer les pages aux moteurs de recherche.
 */
export function GET() {
  return new Response(process.env.VERCEL_GIT_COMMIT_SHA ?? "local", {
    headers: { "content-type": "text/plain; charset=utf-8", "x-robots-tag": "noindex" },
  });
}

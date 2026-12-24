/**
 * The commit served in production, as plain text. The IndexNow workflow (.github/workflows/indexnow.yml) waits for
 * this URL to return the commit it has just received before announcing the pages to the search engines.
 */
export function GET() {
  return new Response(process.env.VERCEL_GIT_COMMIT_SHA ?? "local", {
    headers: { "content-type": "text/plain; charset=utf-8", "x-robots-tag": "noindex" },
  });
}

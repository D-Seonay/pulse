// Announces the site's pages to the search engines that follow IndexNow (Bing, and through it DuckDuckGo and ChatGPT
// search, Yandex, Seznam, Naver): they come and read them within minutes, instead of waiting for their next visit.
// Google does not follow IndexNow: for Google, the sitemap declared in Search Console is enough.
//
// Usage: node scripts/indexnow.mjs [https://pulserecovery.app]
// The key is the name of the file public/<32 hexadecimal characters>.txt, which contains the same key: it proves
// to the search engine that the announcement comes from the site's owner.
import { readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const siteUrl = (process.argv[2] ?? "https://pulserecovery.app").replace(/\/+$/, "");
const publicDir = join(dirname(fileURLToPath(import.meta.url)), "..", "public");
const keyFile = readdirSync(publicDir).find((name) => /^[0-9a-f]{32}\.txt$/.test(name));
if (!keyFile) throw new Error("No IndexNow key in public/ (a <32 hex>.txt file).");
const key = keyFile.slice(0, -4);

const sitemap = await fetch(`${siteUrl}/sitemap.xml`).then((response) => {
  if (!response.ok) throw new Error(`sitemap.xml: HTTP ${response.status}`);
  return response.text();
});
const urlList = [...sitemap.matchAll(/<loc>([^<]+)<\/loc>/g)].map((match) => match[1]);
if (urlList.length === 0) throw new Error("The sitemap contains no URL.");

const response = await fetch("https://api.indexnow.org/indexnow", {
  method: "POST",
  headers: { "content-type": "application/json; charset=utf-8" },
  body: JSON.stringify({ host: new URL(siteUrl).host, key, keyLocation: `${siteUrl}/${keyFile}`, urlList }),
});
// 200: received; 202: received, the key will be checked later. The rest is an error (403: key not found on the site).
console.log(`IndexNow: ${urlList.length} URLs, HTTP ${response.status}`);
if (response.status !== 200 && response.status !== 202) {
  console.error(await response.text());
  process.exit(1);
}

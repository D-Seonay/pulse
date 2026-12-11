// Annonce les pages du site aux moteurs qui suivent IndexNow (Bing, et par lui DuckDuckGo et la recherche de ChatGPT,
// Yandex, Seznam, Naver) : ils viennent les lire dans les minutes qui suivent, au lieu d'attendre leur prochain passage.
// Google ne suit pas IndexNow : pour lui, le plan du site déclaré dans la Search Console suffit.
//
// Usage : node scripts/indexnow.mjs [https://pulserecovery.app]
// La clé est le nom du fichier public/<32 caractères hexadécimaux>.txt, qui contient la même clé : c'est la preuve,
// pour le moteur, que l'annonce vient du propriétaire du site.
import { readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const siteUrl = (process.argv[2] ?? "https://pulserecovery.app").replace(/\/+$/, "");
const publicDir = join(dirname(fileURLToPath(import.meta.url)), "..", "public");
const keyFile = readdirSync(publicDir).find((name) => /^[0-9a-f]{32}\.txt$/.test(name));
if (!keyFile) throw new Error("Aucune clé IndexNow dans public/ (un fichier <32 hex>.txt).");
const key = keyFile.slice(0, -4);

const sitemap = await fetch(`${siteUrl}/sitemap.xml`).then((response) => {
  if (!response.ok) throw new Error(`sitemap.xml : HTTP ${response.status}`);
  return response.text();
});
const urlList = [...sitemap.matchAll(/<loc>([^<]+)<\/loc>/g)].map((match) => match[1]);
if (urlList.length === 0) throw new Error("Le plan du site ne contient aucune adresse.");

const response = await fetch("https://api.indexnow.org/indexnow", {
  method: "POST",
  headers: { "content-type": "application/json; charset=utf-8" },
  body: JSON.stringify({ host: new URL(siteUrl).host, key, keyLocation: `${siteUrl}/${keyFile}`, urlList }),
});
// 200 : reçu ; 202 : reçu, la clé sera vérifiée plus tard. Le reste est une erreur (403 : clé introuvable sur le site).
console.log(`IndexNow : ${urlList.length} adresses, HTTP ${response.status}`);
if (response.status !== 200 && response.status !== 202) {
  console.error(await response.text());
  process.exit(1);
}

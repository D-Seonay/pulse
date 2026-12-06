# Site vitrine de Pulse

Next.js 16 et Tailwind 4, dans `site/`. Aucun traceur, aucun cookie.

- `npm run dev` : serveur local. `npm run build` : build de production.
- `npm test` (Vitest), `npm run typecheck`, `npm run lint`, `npm run e2e` (Playwright).
- Vercel : dossier racine `site`. `vercel.json` saute le build si rien n'a changé ici depuis le dernier déploiement (`$VERCEL_GIT_PREVIOUS_SHA`).
- CI : le job « Site » de `.github/workflows/ci.yml` lance `npm ci`, le lint, le typage, Vitest et le build dès qu'un fichier de `site/` ou de `docs/` change. Playwright (`npm run e2e`) reste à lancer à la main.
- Deux langues : le français à la racine (`src/app/(fr)`), l'anglais sous `/en` (`src/app/(en)`), chacune avec sa mise en page racine pour un `<html lang>` juste. Les textes sont dans `src/components/sections/copy.ts` et les fichiers `*-data.ts` ; un composant prend `locale` (« fr » par défaut). Chaque accueil déclare les `hreflang` fr, en et x-default. La page 404 est globale (`src/app/global-not-found.tsx`, en français).
- Captures : `public/screens/` et les écrans dessinés montrent l'app en français, y compris sur la page anglaise, qui le dit dans chaque texte alternatif. Les captures anglaises restent à prendre sur l'iPhone.
- Confidentialité et assistance : pages statiques de `docs/` (GitHub Pages), en français et en anglais (`docs/*/en/`). Le site y redirige depuis `/confidentialite`, `/support`, `/en/privacy` et `/en/support`.
- `APP_STORE_LIVE` dans `src/lib/config.ts` : à `true` depuis l'approbation d'Apple (2026-11-24).
- `CONTACT_EMAIL` dans `src/lib/config.ts` : à renseigner, sinon le build de production échoue.
- `NEXT_PUBLIC_SITE_URL` (facultatif) fixe l'URL canonique du site. Sans elle, l'URL vient de `VERCEL_PROJECT_PRODUCTION_URL`. Elle est figée au build (canonical, sitemap, robots, JSON-LD, og:image) : après avoir rattaché un domaine personnalisé, redéploie. Sur une préversion Vercel, l'og:image pointe vers l'hôte de production, pas vers la préversion.
- Lien du badge anglais : la fiche française affichée en anglais (`?l=en-GB`). L'adresse sans pays répond 404 dans un navigateur d'ordinateur tant que l'app n'est pas dans le store américain (#193) ; à reprendre ensuite, dans `src/lib/config.ts`.
- Badge App Store : `public/badges/app-store-en.svg` est le badge officiel noir « Download on the App Store » (en-US, `Download_on_the_App_Store_Badge_US-UK_RGB_blk_4SVG_092917`), téléchargé tel quel le 6 décembre 2026 depuis la même API (`…/black/en-us`). `public/badges/app-store-fr.svg` est le badge officiel noir « Télécharger dans l'App Store » (fr-FR, `Download_on_the_App_Store_Badge_FR_RGB_blk_100517`), téléchargé tel quel le 23 novembre 2026 depuis les outils marketing d'Apple (https://toolbox.marketingtools.apple.com/app-store/, API `https://toolbox.marketingtools.apple.com/api/v2/badges/download-on-the-app-store/black/fr-fr`). Ne pas le modifier ; 40 px de haut minimum à l'écran, marge libre d'un quart de sa hauteur.

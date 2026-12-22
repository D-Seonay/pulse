import type { Metadata } from "next";
import Link from "next/link";
import { SITE_URL } from "@/lib/config";
import { HOME_PATH } from "@/lib/i18n";
import { NotFoundEvent } from "@/components/analytics/NotFoundEvent";
import { SiteDocument } from "@/components/SiteDocument";
import { Footer } from "@/components/sections/Footer";
import { Nav } from "@/components/sections/Nav";
import { Grain } from "@/components/visual/Grain";
import { PulseTrace } from "@/components/visual/PulseTrace";
import { RegistrationMarks } from "@/components/visual/RegistrationMarks";

export const metadata: Metadata = {
  metadataBase: new URL(SITE_URL),
  title: "Page introuvable · Page not found | Pulse",
  robots: { index: false },
};

const homeLink =
  "focus-ring mt-7 inline-flex h-12 items-center rounded-full bg-ink px-6 text-[15px] font-medium text-paper transition-colors hover:bg-ink/85";

/**
 * La page 404 : le nombre en points d'encre, un tracé de pouls plat des deux côtés, et le chemin de l'accueil.
 * Avec une mise en page racine par langue, aucune mise en page ne peut l'accueillir : c'est la page 404 globale
 * (`experimental.globalNotFound` dans next.config.ts), avec son propre document. Next.js la sert telle quelle pour
 * toute adresse inconnue, sans lui dire laquelle : elle ne peut pas suivre la langue de l'adresse (/en). Elle parle
 * donc les deux, le français d'abord (le document, comme la racine), l'anglais ensuite avec son propre `lang`, chacun
 * avec le lien vers son accueil.
 */
export default function GlobalNotFound() {
  return (
    <SiteDocument locale="fr">
      <Nav anchorBase="/" />
      <main id="contenu" className="relative isolate flex flex-1 flex-col justify-center overflow-clip border-b border-rule">
        <Grain />
        <RegistrationMarks className="top-16 sm:top-20" />
        <div className="relative mx-auto w-full max-w-6xl px-4 pt-32 pb-20 sm:px-6 sm:pt-40 sm:pb-28">
          <p aria-hidden="true" className="dot-numeral text-[clamp(9.5rem,2rem+30vw,24rem)]">
            404
          </p>
          <div aria-hidden="true" className="mt-4 flex items-center gap-4 sm:mt-6">
            <span className="h-px flex-1 bg-ink/50" />
            <PulseTrace progress={1} dot className="h-14 w-auto text-ink sm:h-20" />
            <span className="h-px flex-1 bg-ink/50" />
          </div>
          <div className="mt-8 grid gap-12 sm:mt-10 md:grid-cols-2 md:gap-14">
            <div>
              <h1 className="font-display text-[clamp(2.25rem,1rem+3vw,3.25rem)] leading-[0.95] font-black tracking-[-0.045em] text-balance">
                Pas de pouls sur cette page.
              </h1>
              <p className="mt-4 max-w-[46ch] text-[17px] leading-relaxed text-muted sm:text-lg">
                Le lien est cassé ou la page a changé d&apos;adresse. L&apos;accueil, lui, est bien là.
              </p>
              <Link href={HOME_PATH.fr} className={homeLink}>
                Retour à l&apos;accueil
              </Link>
            </div>
            <section lang="en" aria-labelledby="not-found-en" className="md:border-l md:border-rule md:pl-14">
              <h2
                id="not-found-en"
                className="font-display text-[clamp(2.25rem,1rem+3vw,3.25rem)] leading-[0.95] font-black tracking-[-0.045em] text-balance"
              >
                No pulse on this page.
              </h2>
              <p className="mt-4 max-w-[46ch] text-[17px] leading-relaxed text-muted sm:text-lg">
                The link is broken or the page has moved. The home page is still here.
              </p>
              <Link href={HOME_PATH.en} hrefLang="en" className={homeLink}>
                Back to the home page
              </Link>
            </section>
          </div>
        </div>
      </main>
      <Footer anchorBase="/" />
      <NotFoundEvent />
    </SiteDocument>
  );
}

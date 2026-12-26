import type { Metadata } from "next";
import Link from "next/link";
import { AnalyticsOptOut } from "@/components/legal/AnalyticsOptOut";
import { Email, ExternalLink, Fact, legalLink, Rubrique } from "@/components/legal/LegalParts";
import { Footer } from "@/components/sections/Footer";
import { Nav } from "@/components/sections/Nav";
import { Grain } from "@/components/visual/Grain";
import { PRIVACY_URL, STUDIO_URL } from "@/lib/config";
import { LEGAL_LANGUAGES, LEGAL_PATH, OG_LOCALE } from "@/lib/i18n";

const description = "Mentions légales du site et de l'application Pulse, édités par Seonay Studio.";

export const metadata: Metadata = {
  title: "Mentions légales",
  description,
  alternates: { canonical: LEGAL_PATH.fr, languages: LEGAL_LANGUAGES },
  // Sharing the page carries its own title and URL, not the home page's inherited from the layout.
  openGraph: {
    type: "website",
    siteName: "Pulse",
    locale: OG_LOCALE.fr,
    alternateLocale: [OG_LOCALE.en],
    url: LEGAL_PATH.fr,
    title: "Mentions légales | Pulse",
    description,
  },
};

export default function MentionsLegales() {
  return (
    <>
      <Nav anchorBase="/" otherLanguageHref={LEGAL_PATH.en} />
      <main id="contenu" className="relative isolate flex-1 overflow-clip">
        <Grain />
        <div className="relative mx-auto max-w-6xl px-4 pt-32 pb-20 sm:px-6 sm:pt-40 sm:pb-28">
          <header className="mb-12 sm:mb-16">
            <h1 className="font-display text-[clamp(2.75rem,0.5rem+7vw,6rem)] leading-[0.88] font-black tracking-[-0.05em] text-balance">
              Mentions légales
            </h1>
            <p className="mt-5 max-w-[52ch] text-[17px] leading-relaxed text-muted sm:text-lg">
              Ce qu&apos;il faut savoir sur qui édite ce site et l&apos;application Pulse, et où ils sont hébergés.
            </p>
            <p className="mt-4 text-[15px] text-muted">
              <Link href={LEGAL_PATH.en} lang="en" hrefLang="en" className={legalLink}>
                Read this page in English
              </Link>
            </p>
            <div aria-hidden="true" className="legal-dots mt-10 h-3 sm:mt-12" />
          </header>

          <Rubrique id="editeur" number={1} title="Éditeur du site et de l'application">
            <dl>
              <Fact label="Éditeur">
                <ExternalLink href={STUDIO_URL}>Seonay Studio</ExternalLink> (seonay.com)
              </Fact>
              <Fact label="Nom commercial du service">Pulse</Fact>
              <Fact label="Siège social">France</Fact>
              <Fact label="Courrier électronique">
                <Email placeholder="adresse à venir" />
              </Fact>
              <Fact label="Directeur de la publication">Le représentant légal de Seonay Studio</Fact>
            </dl>
          </Rubrique>

          <Rubrique id="hebergement" number={2} title="Hébergement">
            <p>
              Le site est hébergé par Vercel Inc., 340 S Lemon Ave #4133, Walnut, CA 91789, États-Unis (
              <ExternalLink href="https://vercel.com">vercel.com</ExternalLink>).
            </p>
            <p>
              Les pages Confidentialité et Assistance sont servies par GitHub Pages (GitHub, Inc., 88 Colin P Kelly Jr
              St, San Francisco, CA 94107, États-Unis).
            </p>
            <p>
              L&apos;application Pulse fonctionne sans serveur : elle ne dépend d&apos;aucun hébergeur. Ses statistiques
              d&apos;usage anonymes arrivent sur le serveur de mesure d&apos;audience que l&apos;éditeur gère lui-même, en
              France.
            </p>
          </Rubrique>

          <Rubrique id="propriete" number={3} title="Propriété intellectuelle">
            <p>
              Le nom Pulse, le logo, les textes, les captures d&apos;écran et les visuels de ce site et de l&apos;application sont la
              propriété de Seonay Studio. Toute reproduction sans autorisation écrite est interdite.
            </p>
            <p>
              La carte musculaire de l&apos;application utilise MuscleMap, distribué sous licence MIT. Apple, iPhone, Apple
              Santé et App Store sont des marques d&apos;Apple Inc.
            </p>
          </Rubrique>

          <Rubrique id="donnees" number={4} title="Données personnelles et cookies">
            <p>
              Ce site ne dépose aucun cookie et n&apos;affiche aucune publicité.
            </p>
            <p>
              Il mesure son audience avec <ExternalLink href="https://umami.is">Umami</ExternalLink>, un logiciel libre
              installé sur un serveur que l&apos;éditeur gère lui-même, en France. C&apos;est un outil sans cookie qui ne crée aucun identifiant durable et ne suit pas d&apos;un site à l&apos;autre.
              Seuls des chiffres agrégés en sortent : pages vues, site d&apos;origine, pays, type d&apos;appareil et de
              navigateur ; jusqu&apos;où les pages sont lues, quelles parties de l&apos;accueil et quels guides sont lus,
              quelles questions de la FAQ sont ouvertes ; les clics sur le badge de l&apos;App Store, les guides, le
              changement de langue, l&apos;adresse de contact et les liens vers d&apos;autres sites ; la vitesse
              d&apos;affichage des pages et les erreurs techniques qui s&apos;y produisent (le message d&apos;erreur et la
              page concernée). Ils servent uniquement à savoir combien de personnes découvrent Pulse, par où elles
              arrivent, ce qui les mène à l&apos;App Store et si le site fonctionne bien.
            </p>
            <p>
              Ton adresse IP sert seulement, au moment de la visite, à en déduire le pays et à reconnaître une même visite :
              elle n&apos;est pas enregistrée dans les statistiques. Celles-ci sont conservées 6 mois, ne sont transmises à
              aucun tiers et ne quittent pas l&apos;Union européenne. Cette mesure repose sur l&apos;intérêt légitime de l&apos;éditeur à connaître l&apos;audience de son site.
            </p>
            <p>
              Tu peux t&apos;y opposer à tout moment. Le bouton ci-dessous enregistre ton choix dans ce navigateur (stockage
              local, sans cookie) ; dès lors, plus rien n&apos;est envoyé à Umami. Il vaut pour ce navigateur seulement : à
              refaire si tu effaces les données du site ou changes d&apos;appareil.
            </p>
            <AnalyticsOptOut />
            <p>
              Comme tout hébergeur, Vercel peut conserver des journaux techniques de connexion, nécessaires au
              fonctionnement du serveur. Ce que l&apos;application fait des données de santé, et ses statistiques d&apos;usage
              anonymes, sont décrits dans la{" "}
              <ExternalLink href={PRIVACY_URL}>politique de confidentialité de Pulse</ExternalLink>.
            </p>
          </Rubrique>

          <Rubrique id="contact" number={5} title="Contact">
            <p>
              Pour toute question sur le site, l&apos;application ou ces mentions : <Email placeholder="adresse à venir" />.
            </p>
          </Rubrique>

          <div className="border-t border-rule pt-8">
            <Link href="/" className={`${legalLink} text-[15px] font-medium`}>
              Retour à l&apos;accueil
            </Link>
          </div>
        </div>
      </main>
      <Footer anchorBase="/" otherLanguageHref={LEGAL_PATH.en} />
    </>
  );
}

import type { Metadata } from "next";
import Link from "next/link";
import { AnalyticsOptOut } from "@/components/legal/AnalyticsOptOut";
import { Email, ExternalLink, Fact, legalLink, Rubrique } from "@/components/legal/LegalParts";
import { Footer } from "@/components/sections/Footer";
import { Nav } from "@/components/sections/Nav";
import { Grain } from "@/components/visual/Grain";
import { PRIVACY_URL_EN, STUDIO_URL } from "@/lib/config";
import { HOME_PATH, LEGAL_LANGUAGES, LEGAL_PATH, OG_LOCALE } from "@/lib/i18n";

const description = "Legal notice of the Pulse website and app, published by Seonay Studio.";

export const metadata: Metadata = {
  title: "Legal notice",
  description,
  alternates: { canonical: LEGAL_PATH.en, languages: LEGAL_LANGUAGES },
  // Sharing the page carries its own title and URL, not the home page's inherited from the layout.
  openGraph: {
    type: "website",
    siteName: "Pulse",
    locale: OG_LOCALE.en,
    alternateLocale: [OG_LOCALE.fr],
    url: LEGAL_PATH.en,
    title: "Legal notice | Pulse",
    description,
  },
};

/** The legal notice in English: pulserecovery.app/en/legal, a translation of /mentions-legales. */
export default function LegalNotice() {
  return (
    <>
      <Nav anchorBase={HOME_PATH.en} locale="en" otherLanguageHref={LEGAL_PATH.fr} />
      <main id="contenu" className="relative isolate flex-1 overflow-clip">
        <Grain />
        <div className="relative mx-auto max-w-6xl px-4 pt-32 pb-20 sm:px-6 sm:pt-40 sm:pb-28">
          <header className="mb-12 sm:mb-16">
            <h1 className="font-display text-[clamp(2.75rem,0.5rem+7vw,6rem)] leading-[0.88] font-black tracking-[-0.05em] text-balance">
              Legal notice
            </h1>
            <p className="mt-5 max-w-[52ch] text-[17px] leading-relaxed text-muted sm:text-lg">
              Who publishes this website and the Pulse app, and where they are hosted.
            </p>
            <p className="mt-4 max-w-[52ch] text-[15px] leading-relaxed text-muted">
              This page is a translation of the{" "}
              <Link href={LEGAL_PATH.fr} lang="fr" hrefLang="fr" className={legalLink}>
                French legal notice
              </Link>
              . If the two differ, the French version prevails.
            </p>
            <div aria-hidden="true" className="legal-dots mt-10 h-3 sm:mt-12" />
          </header>

          <Rubrique id="publisher" number={1} title="Publisher of the website and the app">
            <dl>
              <Fact label="Publisher">
                <ExternalLink href={STUDIO_URL}>Seonay Studio</ExternalLink> (seonay.com)
              </Fact>
              <Fact label="Trade name of the service">Pulse</Fact>
              <Fact label="Registered office">France</Fact>
              <Fact label="Email">
                <Email placeholder="address to come" />
              </Fact>
              <Fact label="Publication director">The legal representative of Seonay Studio</Fact>
            </dl>
          </Rubrique>

          <Rubrique id="hosting" number={2} title="Hosting">
            <p>
              The website is hosted by Vercel Inc., 340 S Lemon Ave #4133, Walnut, CA 91789, United States (
              <ExternalLink href="https://vercel.com">vercel.com</ExternalLink>).
            </p>
            <p>
              The Privacy and Support pages are served by GitHub Pages (GitHub, Inc., 88 Colin P Kelly Jr St, San
              Francisco, CA 94107, United States).
            </p>
            <p>
              The Pulse app works without a server: it does not depend on any host. Its anonymous usage statistics reach
              the audience measurement server the publisher runs himself, in France.
            </p>
          </Rubrique>

          <Rubrique id="intellectual-property" number={3} title="Intellectual property">
            <p>
              The Pulse name, the logo, the texts, the screenshots and the visuals of this website and of the app are the
              property of Seonay Studio. Any reproduction without written permission is prohibited.
            </p>
            <p>
              The app&apos;s muscle map uses MuscleMap, distributed under the MIT license. Apple, iPhone, Apple Health and
              App Store are trademarks of Apple Inc.
            </p>
          </Rubrique>

          <Rubrique id="personal-data" number={4} title="Personal data and cookies">
            <p>This website sets no cookies and shows no ads.</p>
            <p>
              It measures its audience with <ExternalLink href="https://umami.is">Umami</ExternalLink>, open-source software
              installed on a server the publisher runs himself, in France. It is a cookieless tool that creates no lasting identifier and does not track you from one site
              to another. Only aggregated figures come out of it: page views, referring site, country, type of device and
              browser; how far pages are read, which parts of the home page and which guides are read, which FAQ
              questions are opened; clicks on the App Store badge, the guides, the language switch, the contact address
              and links to other sites; how fast pages load and the technical errors that occur on them (the error
              message and the page concerned). They are only used to know how many people discover Pulse, where they
              come from, what leads them to the App Store and whether the site works well.
            </p>
            <p>
              Your IP address is only used during the visit, to work out the country and recognise a single visit: it is
              not stored in the statistics. They are kept for 6 months, shared with no third party and never leave the
              European Union. This measurement relies on the publisher&apos;s legitimate interest in knowing its website&apos;s audience.
            </p>
            <p>
              You can object to it at any time. The button below saves your choice in this browser (local storage, no
              cookie); from then on, nothing is sent to Umami. It only applies to this browser: do it again if you clear
              the site&apos;s data or switch devices.
            </p>
            <AnalyticsOptOut locale="en" />
            <p>
              Like any host, Vercel may keep technical connection logs, which the server needs to work. What the app does
              with health data, and its anonymous usage statistics, are described in the{" "}
              <ExternalLink href={PRIVACY_URL_EN}>Pulse privacy policy</ExternalLink>
              .
            </p>
          </Rubrique>

          <Rubrique id="contact" number={5} title="Contact">
            <p>
              For any question about the website, the app or this notice: <Email placeholder="address to come" />.
            </p>
          </Rubrique>

          <div className="border-t border-rule pt-8">
            <Link href={HOME_PATH.en} className={`${legalLink} text-[15px] font-medium`}>
              Back to the home page
            </Link>
          </div>
        </div>
      </main>
      <Footer anchorBase={HOME_PATH.en} locale="en" otherLanguageHref={LEGAL_PATH.fr} />
    </>
  );
}

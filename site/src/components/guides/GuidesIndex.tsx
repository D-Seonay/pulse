import { Breadcrumb, GuideCard } from "@/components/guides/GuideArticle";
import { Footer } from "@/components/sections/Footer";
import { Nav } from "@/components/sections/Nav";
import { Grain } from "@/components/visual/Grain";
import { GUIDES_BY_LOCALE, GUIDES_PATHS } from "@/guides";
import { GUIDE_COPY } from "@/guides/copy";
import { SITE_URL } from "@/lib/config";
import { guidesIndexJsonLd } from "@/lib/guide-seo";
import { HOME_PATH, type Locale } from "@/lib/i18n";
import { jsonLdScript } from "@/lib/seo";

/** La page des guides d'une langue : un titre, une phrase, puis chaque guide en carte. */
export function GuidesIndex({ locale }: { locale: Locale }) {
  const copy = GUIDE_COPY[locale];
  const other: Locale = locale === "fr" ? "en" : "fr";
  return (
    <>
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{ __html: jsonLdScript(guidesIndexJsonLd(SITE_URL, locale)) }}
      />
      <Nav anchorBase={HOME_PATH[locale]} locale={locale} otherLanguageHref={GUIDES_PATHS[other]} />
      <main id="contenu" className="relative isolate flex-1 overflow-clip">
        <Grain />
        <div className="relative mx-auto max-w-6xl px-4 pt-28 pb-20 sm:px-6 sm:pt-36 sm:pb-28">
          <Breadcrumb locale={locale} />
          <header className="mt-8 mb-12 sm:mb-16">
            <h1 className="font-display text-[clamp(2.75rem,0.5rem+7vw,6rem)] leading-[0.88] font-black tracking-[-0.05em] text-balance">
              {copy.index.title}
            </h1>
            <p className="mt-6 max-w-[56ch] text-[17px] leading-relaxed text-muted sm:text-lg">{copy.index.lead}</p>
            <div aria-hidden="true" className="legal-dots mt-10 h-3 sm:mt-12" />
          </header>
          <ul className="grid gap-5 md:grid-cols-2 lg:grid-cols-3">
            {GUIDES_BY_LOCALE[locale].map((guide) => (
              <li key={guide.slug}>
                <GuideCard guide={guide} headingLevel="h2" placement="index" />
              </li>
            ))}
          </ul>
        </div>
      </main>
      <Footer anchorBase={HOME_PATH[locale]} locale={locale} otherLanguageHref={GUIDES_PATHS[other]} />
    </>
  );
}

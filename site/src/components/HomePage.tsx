import { ScrollDepth } from "@/components/analytics/ScrollDepth";
import { SectionViews } from "@/components/analytics/SectionViews";
import { Faq } from "@/components/sections/Faq";
import { Features } from "@/components/sections/Features";
import { FinalCta } from "@/components/sections/FinalCta";
import { Footer } from "@/components/sections/Footer";
import { GuidesTeaser } from "@/components/sections/GuidesTeaser";
import { Hero } from "@/components/sections/Hero";
import { Nav } from "@/components/sections/Nav";
import { Numbers } from "@/components/sections/Numbers";
import { Privacy } from "@/components/sections/Privacy";
import { ScoreSimulator } from "@/components/sections/ScoreSimulator";
import { SITE_URL } from "@/lib/config";
import type { Locale } from "@/lib/i18n";
import { homeJsonLd, jsonLdScript } from "@/lib/seo";

/** L'accueil, dans une langue : les mêmes sections, les mêmes ancres, les textes et le badge de cette langue. */
export function HomePage({ locale }: { locale: Locale }) {
  return (
    <>
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{ __html: jsonLdScript(homeJsonLd(SITE_URL, locale)) }}
      />
      <Nav locale={locale} />
      <main id="contenu" className="flex-1">
        <Hero locale={locale} />
        <ScoreSimulator locale={locale} />
        <Features locale={locale} />
        <Privacy locale={locale} />
        <Numbers locale={locale} />
        <GuidesTeaser locale={locale} />
        <Faq locale={locale} />
        <FinalCta locale={locale} />
      </main>
      <Footer locale={locale} />
      <SectionViews />
      <ScrollDepth />
    </>
  );
}

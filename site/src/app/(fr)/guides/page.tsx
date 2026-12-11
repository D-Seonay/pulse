import type { Metadata } from "next";
import { Breadcrumb, GuideCard } from "@/components/guides/GuideArticle";
import { Footer } from "@/components/sections/Footer";
import { Nav } from "@/components/sections/Nav";
import { Grain } from "@/components/visual/Grain";
import { GUIDES, GUIDES_PATH } from "@/guides";
import { SITE_URL } from "@/lib/config";
import { GUIDES_INDEX_META, guidesIndexJsonLd } from "@/lib/guide-seo";
import { jsonLdScript } from "@/lib/seo";

export const metadata: Metadata = {
  title: GUIDES_INDEX_META.title,
  description: GUIDES_INDEX_META.description,
  alternates: { canonical: GUIDES_PATH },
  openGraph: { type: "website", url: GUIDES_PATH, title: GUIDES_INDEX_META.title, description: GUIDES_INDEX_META.description },
};

/** La page des guides : un titre, une phrase, puis chaque guide en carte. */
export default function GuidesPage() {
  return (
    <>
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: jsonLdScript(guidesIndexJsonLd(SITE_URL)) }} />
      <Nav anchorBase="/" />
      <main id="contenu" className="relative isolate flex-1 overflow-clip">
        <Grain />
        <div className="relative mx-auto max-w-6xl px-4 pt-28 pb-20 sm:px-6 sm:pt-36 sm:pb-28">
          <Breadcrumb />
          <header className="mt-8 mb-12 sm:mb-16">
            <h1 className="font-display text-[clamp(2.75rem,0.5rem+7vw,6rem)] leading-[0.88] font-black tracking-[-0.05em] text-balance">
              Récupérer, puis progresser.
            </h1>
            <p className="mt-6 max-w-[56ch] text-[17px] leading-relaxed text-muted sm:text-lg">
              Des guides courts et sourcés sur ce qui fait progresser en musculation : le sommeil, la variabilité cardiaque, la
              fréquence cardiaque au repos, le repos, les courbatures, le volume et la surcharge progressive.
            </p>
            <div aria-hidden="true" className="legal-dots mt-10 h-3 sm:mt-12" />
          </header>
          <ul className="grid gap-5 md:grid-cols-2 lg:grid-cols-3">
            {GUIDES.map((guide) => (
              <li key={guide.slug}>
                <GuideCard guide={guide} headingLevel="h2" />
              </li>
            ))}
          </ul>
        </div>
      </main>
      <Footer anchorBase="/" />
    </>
  );
}

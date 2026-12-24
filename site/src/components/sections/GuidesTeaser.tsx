import Link from "next/link";
import { GuideCard } from "@/components/guides/GuideArticle";
import { guideByKey, GUIDES_BY_LOCALE, GUIDES_PATHS, type Guide, type GuideKey } from "@/guides";
import { GUIDE_COPY } from "@/guides/copy";
import type { Locale } from "@/lib/i18n";

/** The guides featured on the home page: the night, HRV and volume, the three questions at the heart of the score. */
const FEATURED: GuideKey[] = ["recoveryScore", "sleep", "hrv"];

/** On the home page, before the FAQ: three guides in the page's language and a link to all of them. */
export function GuidesTeaser({ locale = "fr" }: { locale?: Locale } = {}) {
  const copy = GUIDE_COPY[locale];
  const featured = FEATURED.map((key) => guideByKey(key, locale)).filter((guide): guide is Guide => guide !== undefined);
  return (
    <section id="guides" data-track-section="guides" aria-labelledby="guides-title" className="scroll-mt-20 border-b border-rule">
      <div className="mx-auto max-w-6xl px-4 py-20 sm:px-6 sm:py-28">
        <p className="font-mono text-[11px] tracking-[0.18em] text-muted uppercase">{copy.guides}</p>
        <h2
          id="guides-title"
          className="mt-4 max-w-[18ch] font-display text-[clamp(2.25rem,1rem+4.5vw,4.5rem)] leading-[0.92] font-black tracking-[-0.045em] text-balance"
        >
          {copy.teaser.title}
        </h2>
        <p className="mt-6 max-w-[52ch] text-[17px] leading-relaxed text-muted sm:text-lg">{copy.teaser.lead}</p>
        <ul className="mt-12 grid gap-5 md:grid-cols-3">
          {featured.map((guide) => (
            <li key={guide.slug}>
              <GuideCard guide={guide} placement="home" />
            </li>
          ))}
        </ul>
        <p className="mt-8">
          <Link
            href={GUIDES_PATHS[locale]}
            className="focus-ring rounded-sm text-[15px] font-medium underline decoration-rule decoration-2 underline-offset-[5px] transition-colors hover:decoration-ink"
          >
            {copy.teaser.all(GUIDES_BY_LOCALE[locale].length)}
          </Link>
        </p>
      </div>
    </section>
  );
}

import Link from "next/link";
import { AppStoreBadge } from "@/components/AppStoreBadge";
import { GuideReadSentinel } from "@/components/analytics/GuideReadSentinel";
import { TrackedLink } from "@/components/analytics/TrackedLink";
import { Footer } from "@/components/sections/Footer";
import { Nav } from "@/components/sections/Nav";
import { Grain } from "@/components/visual/Grain";
import { formatGuideDate, guideByKey, GUIDES_PATHS, guidePath, translationOf, type Guide } from "@/guides";
import { GUIDE_COPY } from "@/guides/copy";
import { outboundTarget } from "@/lib/analytics";
import { SITE_URL } from "@/lib/config";
import { guideJsonLd } from "@/lib/guide-seo";
import { HOME_PATH, type Locale } from "@/lib/i18n";
import { jsonLdScript } from "@/lib/seo";

export const guideLink =
  "focus-ring rounded-sm underline decoration-rule decoration-2 underline-offset-[5px] transition-colors hover:decoration-ink";

/** Un lien du fil d'Ariane : au moins 24 px de haut, la cible minimale de WCAG 2.5.8, pour un texte de 12 px. */
const crumbLink = `${guideLink} inline-flex min-h-6 items-center`;

/** Le fil d'Ariane visible : Accueil › Guides › le guide (ou Accueil › Guides sur la page des guides). */
export function Breadcrumb({ locale, current }: { locale: Locale; current?: string }) {
  const copy = GUIDE_COPY[locale];
  return (
    <nav aria-label={copy.breadcrumb} className="font-mono text-[12px] tracking-[0.14em] text-muted uppercase">
      <ol className="flex flex-wrap items-center gap-x-2 gap-y-1">
        <li>
          <Link href={HOME_PATH[locale]} className={crumbLink}>
            {copy.home}
          </Link>
        </li>
        <li aria-hidden="true">/</li>
        <li>
          {current ? (
            <Link href={GUIDES_PATHS[locale]} className={crumbLink}>
              {copy.guides}
            </Link>
          ) : (
            <span aria-current="page">{copy.guides}</span>
          )}
        </li>
        {current ? (
          <>
            <li aria-hidden="true">/</li>
            <li aria-current="page" className="max-w-[40ch] truncate normal-case tracking-normal">
              {current}
            </li>
          </>
        ) : null}
      </ol>
    </nav>
  );
}

/** Where a guide card sits, sent with `guide-open`: the home page teaser, the guides page, or "read next" on a guide. */
export type GuideCardPlacement = "home" | "index" | "related";

/** Une carte vers un guide : son titre et sa description, toute la carte cliquable. */
export function GuideCard({
  guide,
  headingLevel = "h3",
  placement,
}: {
  guide: Guide;
  headingLevel?: "h2" | "h3";
  placement: GuideCardPlacement;
}) {
  const Heading = headingLevel;
  return (
    <article className="group relative flex h-full flex-col rounded-[18px] border border-rule bg-card p-6 transition-colors hover:border-ink/40">
      <Heading className="font-display text-[1.35rem] leading-[1.1] font-black tracking-[-0.03em] text-balance">
        <TrackedLink
          href={guidePath(guide.slug, guide.locale)}
          event="guide-open"
          eventData={{ guide: guide.slug, placement }}
          className="focus-ring rounded-sm after:absolute after:inset-0 after:content-['']"
        >
          {guide.title}
        </TrackedLink>
      </Heading>
      <p className="mt-3 flex-1 text-[15px] leading-relaxed text-muted">{guide.description}</p>
      <p aria-hidden="true" className="mt-5 font-mono text-[11px] tracking-[0.14em] text-ink/70 uppercase">
        {GUIDE_COPY[guide.locale].minutes(guide.minutes)}{" "}
        <span className="transition-transform group-hover:translate-x-1">→</span>
      </p>
    </article>
  );
}

/**
 * La page d'un guide : le fil d'Ariane, le titre, la réponse courte en tête, le sommaire, les parties, ce que Pulse
 * fait de la question avec le badge de l'App Store, les questions fréquentes, les sources et d'autres guides. Une
 * colonne de lecture d'environ 68 caractères, le sommaire collé à gauche sur grand écran. Le lien vers l'autre langue
 * mène à la traduction du guide.
 */
export function GuideArticle({ guide }: { guide: Guide }) {
  const { locale } = guide;
  const copy = GUIDE_COPY[locale];
  const related = guide.related
    .map((key) => guideByKey(key, locale))
    .filter((entry): entry is Guide => entry !== undefined);
  const translation = translationOf(guide);
  const otherLanguageHref = translation ? guidePath(translation.slug, translation.locale) : undefined;
  return (
    <>
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: jsonLdScript(guideJsonLd(SITE_URL, guide)) }} />
      <Nav anchorBase={HOME_PATH[locale]} locale={locale} otherLanguageHref={otherLanguageHref} />
      <main id="contenu" className="relative isolate flex-1 overflow-clip">
        <Grain />
        <div className="relative mx-auto max-w-6xl px-4 pt-28 pb-20 sm:px-6 sm:pt-36 sm:pb-28">
          <Breadcrumb locale={locale} current={guide.title} />

          <header className="mt-8 max-w-[52rem]">
            <h1 className="font-display text-[clamp(2.25rem,0.9rem+4.6vw,4.5rem)] leading-[0.95] font-black tracking-[-0.045em] text-balance">
              {guide.title}
            </h1>
            <p className="mt-6 font-mono text-[11px] tracking-[0.14em] text-muted uppercase">
              {copy.updated} <time dateTime={guide.updated}>{formatGuideDate(guide.updated, locale)}</time> ·{" "}
              {copy.minutes(guide.minutes)} · {copy.publisher}
            </p>
          </header>

          <aside
            aria-labelledby="essentiel"
            className="mt-10 max-w-[52rem] rounded-[18px] border border-ink/15 bg-card p-6 sm:p-8"
          >
            <h2 id="essentiel" className="flex items-center gap-3 font-mono text-[11px] tracking-[0.18em] uppercase">
              <span aria-hidden="true" className="size-2.5 rounded-full bg-signal-paper" />
              {copy.shortAnswer}
            </h2>
            <p className="mt-4 text-[18px] leading-[1.65] text-ink sm:text-[19px]">{guide.answer}</p>
          </aside>

          <div className="mt-14 grid gap-12 lg:grid-cols-[minmax(0,3fr)_minmax(0,9fr)] lg:gap-14">
            <nav aria-label={copy.contents} className="lg:sticky lg:top-28 lg:self-start">
              <h2 className="font-mono text-[11px] tracking-[0.18em] text-muted uppercase">{copy.contents}</h2>
              <ol className="mt-4 grid gap-2.5 text-[15px] leading-snug">
                {guide.sections.map((section, index) => (
                  <li key={section.id} className="flex gap-3">
                    <span aria-hidden="true" className="font-mono text-[12px] text-muted">
                      {index + 1}
                    </span>
                    <a href={`#${section.id}`} className={`${guideLink} decoration-transparent`}>
                      {section.title}
                    </a>
                  </li>
                ))}
              </ol>
            </nav>

            <article className="min-w-0 max-w-[68ch]">
              {guide.sections.map((section) => (
                <section key={section.id} aria-labelledby={section.id} className="guide-prose mb-12 scroll-mt-28">
                  <h2 id={section.id}>{section.title}</h2>
                  {section.content}
                </section>
              ))}

              <section
                aria-labelledby="dans-pulse"
                className="focus-on-ink my-14 rounded-[22px] bg-ink p-7 text-paper sm:p-9"
              >
                <p className="font-mono text-[11px] tracking-[0.18em] text-paper/60 uppercase">{copy.app}</p>
                <h2
                  id="dans-pulse"
                  className="mt-3 font-display text-[1.7rem] leading-[1.05] font-black tracking-[-0.035em] text-balance sm:text-[2rem]"
                >
                  {guide.pulse.title}
                </h2>
                <p className="mt-4 text-[16px] leading-[1.7] text-paper/80">{guide.pulse.text}</p>
                <p className="mt-3 text-[14px] text-paper/60">{copy.appFacts}</p>
                <div className="mt-7 flex flex-wrap items-center gap-x-8 gap-y-5">
                  <AppStoreBadge locale={locale} placement="guide" height={48} captionClassName="text-paper/70!" />
                  <Link
                    href={`${HOME_PATH[locale]}#score`}
                    className="focus-ring rounded-sm text-[15px] text-paper/80 underline decoration-paper/30 decoration-2 underline-offset-[6px] transition-colors hover:text-paper hover:decoration-paper"
                  >
                    {copy.tryScore}
                  </Link>
                </div>
              </section>

              <section aria-labelledby="questions" className="guide-prose mb-12">
                <h2 id="questions">{copy.faq}</h2>
                {guide.faq.map((entry) => (
                  <div key={entry.question}>
                    <h3>{entry.question}</h3>
                    <p>{entry.answer}</p>
                  </div>
                ))}
              </section>

              <section aria-labelledby="sources" className="border-t border-rule pt-8">
                <h2 id="sources" className="font-mono text-[11px] tracking-[0.18em] text-muted uppercase">
                  {copy.sources}
                </h2>
                <ol className="mt-4 grid list-decimal gap-3 pl-5 text-[14px] leading-relaxed text-muted marker:font-mono">
                  {guide.sources.map((source) => (
                    <li key={source.url}>
                      <a
                        href={source.url}
                        target="_blank"
                        rel="noopener noreferrer"
                        data-umami-event="outbound-click"
                        data-umami-event-target={outboundTarget(source.url)}
                        data-umami-event-placement="guide-sources"
                        className={guideLink}
                      >
                        {source.label}
                        {/* Le lien ouvre un nouvel onglet, comme les autres liens « ↗ » du site. */}
                        <span aria-hidden="true"> ↗</span>
                      </a>
                    </li>
                  ))}
                </ol>
                <p className="mt-8 text-[14px] leading-relaxed text-muted">{copy.disclaimer}</p>
              </section>
              <GuideReadSentinel guide={guide.slug} locale={locale} />
            </article>
          </div>

          {related.length > 0 ? (
            <section aria-labelledby="a-lire" className="mt-20 border-t border-rule pt-12">
              <h2
                id="a-lire"
                className="font-display text-[clamp(1.8rem,1.2rem+2vw,2.6rem)] leading-[1] font-black tracking-[-0.04em]"
              >
                {copy.readNext}
              </h2>
              <ul className="mt-8 grid gap-5 md:grid-cols-3">
                {related.map((entry) => (
                  <li key={entry.slug}>
                    <GuideCard guide={entry} placement="related" />
                  </li>
                ))}
              </ul>
              <p className="mt-8">
                <Link href={GUIDES_PATHS[locale]} className={`${guideLink} text-[15px] font-medium`}>
                  {copy.allGuides}
                </Link>
              </p>
            </section>
          ) : null}
        </div>
      </main>
      <Footer anchorBase={HOME_PATH[locale]} locale={locale} otherLanguageHref={otherLanguageHref} />
    </>
  );
}

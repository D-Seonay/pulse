import Link from "next/link";
import { GuideCard } from "@/components/guides/GuideArticle";
import { GUIDES, GUIDES_PATH, guideBySlug, type Guide } from "@/guides";

/** Les guides mis en avant sur l'accueil : la nuit, la VFC et le volume, les trois questions au cœur du score. */
const FEATURED = ["sommeil-et-musculation", "vfc-variabilite-cardiaque", "series-par-muscle-par-semaine"];

/**
 * Sur l'accueil français, avant la FAQ : trois guides et un lien vers tous. Les guides n'existent qu'en français,
 * l'accueil anglais n'a pas cette section.
 */
export function GuidesTeaser() {
  const featured = FEATURED.map(guideBySlug).filter((guide): guide is Guide => guide !== undefined);
  return (
    <section id="guides" aria-labelledby="guides-title" className="scroll-mt-20 border-t border-rule">
      <div className="mx-auto max-w-6xl px-4 py-20 sm:px-6 sm:py-28">
        <p className="font-mono text-[11px] tracking-[0.18em] text-muted uppercase">Guides</p>
        <h2
          id="guides-title"
          className="mt-4 max-w-[18ch] font-display text-[clamp(2.25rem,1rem+4.5vw,4.5rem)] leading-[0.92] font-black tracking-[-0.045em] text-balance"
        >
          Comprendre ce que mesure ta montre.
        </h2>
        <p className="mt-6 max-w-[52ch] text-[17px] leading-relaxed text-muted sm:text-lg">
          Sommeil, VFC, fréquence cardiaque au repos, volume d&apos;entraînement : des guides courts et sourcés.
        </p>
        <ul className="mt-12 grid gap-5 md:grid-cols-3">
          {featured.map((guide) => (
            <li key={guide.slug}>
              <GuideCard guide={guide} />
            </li>
          ))}
        </ul>
        <p className="mt-8">
          <Link
            href={GUIDES_PATH}
            className="focus-ring rounded-sm text-[15px] font-medium underline decoration-rule decoration-2 underline-offset-[5px] transition-colors hover:decoration-ink"
          >
            Les {GUIDES.length} guides
          </Link>
        </p>
      </div>
    </section>
  );
}

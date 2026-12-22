import { RegistrationMarks } from "@/components/visual/RegistrationMarks";
import { PRIVACY_PATH } from "@/lib/config";
import type { Locale } from "@/lib/i18n";
import { COPY } from "./copy";

/**
 * Confidentialité: the negative of the page. The section is ink with a paper
 * halftone, like a print held up as its own negative, and the data's route
 * reads top to bottom with the one stop that stays empty struck out (a hollow
 * node and a struck title). Each line follows the store sheet, section 1. All
 * the text is in the served HTML.
 */
export function Privacy({ locale = "fr" }: { locale?: Locale } = {}) {
  const copy = COPY[locale].privacy;
  return (
    <section
      id="confidentialite"
      data-track-section="privacy"
      aria-labelledby="privacy-title"
      className="focus-on-ink relative isolate overflow-clip bg-ink text-paper"
    >
      <div aria-hidden="true" className="privacy-field" />
      <RegistrationMarks className="text-paper/35!" />

      <div className="relative mx-auto grid max-w-6xl gap-14 px-4 py-24 sm:px-6 sm:py-28 lg:grid-cols-[minmax(0,5fr)_minmax(0,6fr)] lg:gap-20 lg:py-32">
        <div className="lg:sticky lg:top-28 lg:self-start lg:pt-2">
          <p className="inline-flex items-center gap-2 font-mono text-[11px] tracking-[0.18em] text-paper/65 uppercase">
            <span aria-hidden="true" className="size-2 rounded-full bg-signal" />
            {copy.eyebrow}
          </p>
          <h2
            id="privacy-title"
            className="mt-5 font-display text-[clamp(2.5rem,1rem+5vw,4.75rem)] leading-[0.9] font-black tracking-[-0.05em] text-balance"
          >
            {copy.title}
          </h2>
          <p className="mt-6 max-w-[44ch] text-[17px] leading-relaxed text-paper/75">
            {copy.intro}
          </p>
          <a
            href={PRIVACY_PATH[locale]}
            target="_blank"
            rel="noopener noreferrer"
            data-umami-event="privacy-open"
            data-umami-event-placement="privacy-section"
            className="focus-ring mt-8 inline-block rounded-sm text-[15px] font-medium text-paper underline decoration-paper/30 decoration-2 underline-offset-[6px] transition-colors hover:decoration-paper"
          >
            {copy.policyLink}
          </a>
        </div>

        <ul className="privacy-route">
          {copy.route.map((stop) => (
            <li key={stop.id} className="privacy-stop" data-none={stop.none ? "true" : undefined}>
              <p className="font-mono text-[11px] tracking-[0.18em] text-paper/60 uppercase">{stop.where}</p>
              <h3 className="mt-2 font-display text-[clamp(1.6rem,1.2rem+1.6vw,2.4rem)] leading-[1] font-black tracking-[-0.04em] text-balance">
                {stop.none ? <span className="privacy-strike">{stop.title}</span> : stop.title}
              </h3>
              <p className="mt-2.5 max-w-[48ch] text-[16px] leading-relaxed text-paper/75">{stop.body}</p>
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}

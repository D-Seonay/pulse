import { CounterBand } from "@/components/visual/CounterBand";
import { Grain } from "@/components/visual/Grain";
import type { Locale } from "@/lib/i18n";
import { COPY } from "./copy";
import { numbersFor } from "./numbers-data";

/**
 * Les chiffres: five figures that can all be checked in the app's code or the
 * store sheet (numbers-data.ts says where). They roll like a film counter when
 * the band comes into view; the figures are in the served HTML.
 */
export function Numbers({ locale = "fr" }: { locale?: Locale } = {}) {
  const copy = COPY[locale].numbers;
  return (
    <section id="chiffres" data-track-section="numbers" aria-labelledby="numbers-title" className="relative isolate overflow-clip border-b border-rule">
      <Grain />
      <div className="relative mx-auto max-w-6xl px-4 py-24 sm:px-6 sm:py-28 lg:py-32">
        <header className="grid gap-5 lg:grid-cols-[minmax(0,7fr)_minmax(0,5fr)] lg:items-end lg:gap-14">
          <div>
            <p className="inline-flex items-center gap-2 font-mono text-[11px] tracking-[0.18em] text-muted uppercase">
              <span aria-hidden="true" className="size-2 rounded-full bg-signal-paper" />
              {copy.eyebrow}
            </p>
            <h2
              id="numbers-title"
              className="mt-5 font-display text-[clamp(2.5rem,1rem+5vw,4.75rem)] leading-[0.9] font-black tracking-[-0.05em] text-balance text-ink"
            >
              {copy.title}
            </h2>
          </div>
          <p className="max-w-[44ch] text-[17px] leading-relaxed text-muted lg:pb-2">
            {copy.intro}
          </p>
        </header>

        <CounterBand figures={numbersFor(locale)} />
      </div>
    </section>
  );
}

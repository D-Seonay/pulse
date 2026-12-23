import type { CSSProperties } from "react";
import { AppStoreBadge } from "@/components/AppStoreBadge";
import { COPY } from "./copy";
import { todayScreenAlt } from "./features-data";
import { Grain } from "@/components/visual/Grain";
import { PhoneFrame } from "@/components/visual/PhoneFrame";
import { PulseTrace } from "@/components/visual/PulseTrace";
import { RegistrationMarks } from "@/components/visual/RegistrationMarks";
import { APP_STORE_LIVE } from "@/lib/config";
import type { Locale } from "@/lib/i18n";
import { capture } from "@/lib/screens";
import { HeroDarkroom } from "./HeroDarkroom";

/** Delay before an element starts to emerge, on the hero clock (see globals.css). */
const at = (seconds: number) => ({ "--d": `${seconds}s` }) as CSSProperties;

/**
 * The pulse line across the hero. Two copies share the geometry: a pale
 * oscilloscope line that draws itself in the dark and fades with the night,
 * and the halftone trace of the icon, already there in ink, that the
 * developing print reveals.
 */
function HeroTrace() {
  return (
    <div aria-hidden="true" className="hero-trace relative grid grid-cols-[1fr_auto_1fr]">
      {/* Final print: dotted ink, like the icon. */}
      <span className="trace-flank trace-flank-dots" />
      <PulseTrace progress={1} variant="dots" dot className="trace-motif text-ink" dotClassName="dev-dot" />
      <span className="trace-flank trace-flank-dots" />

      {/* In the dark: a pale line drawn left to right, under the red safelight. */}
      <div className="dev-night absolute inset-0 grid grid-cols-[1fr_auto_1fr]">
        <span className="trace-flank trace-flank-line dev-draw-x" style={at(0.1)} />
        <span className="relative">
          <span className="trace-glow dev-glow" />
          <PulseTrace progress={1} className="trace-motif relative text-paper" pathClassName="dev-draw-path" />
        </span>
        <span className="trace-flank trace-flank-line dev-draw-x" style={at(0.62)} />
      </div>
    </div>
  );
}

function PhoneFan({ locale }: { locale: Locale }) {
  const copy = COPY[locale].hero;
  return (
    <div className="hero-fan relative mx-auto flex items-start justify-center">
      <PhoneFrame
        {...capture("stats", locale, copy.statsAlt)}
        sizes="(min-width: 1024px) 270px, 45vw"
        className="fan-side dev-fan"
        style={{ "--fan": "translateX(calc(var(--w) * -0.64)) rotate(-7deg)", ...at(1.3) } as CSSProperties}
      />
      <PhoneFrame
        {...capture("planning", locale, copy.planningAlt)}
        sizes="(min-width: 1024px) 270px, 45vw"
        className="fan-side dev-fan"
        style={{ "--fan": "translateX(calc(var(--w) * 0.64)) rotate(7deg)", ...at(1.42) } as CSSProperties}
      />
      <PhoneFrame
        {...capture("today", locale, todayScreenAlt(locale))}
        priority
        sizes="(min-width: 1024px) 320px, 55vw"
        className="fan-center dev-fan"
        style={{ "--fan": "none", ...at(1.18) } as CSSProperties}
      />
    </div>
  );
}

/**
 * The hero develops like a print: ink first (night, the darkroom), the pulse
 * trace drawn like an ECG, then the halftone comes up and clears to the paper
 * of the morning while the title and the captures emerge. All the text is in
 * the served HTML; the sequence is CSS (opacity, filter, transform), skipped
 * entirely under reduced motion.
 */
export function Hero({ locale = "fr" }: { locale?: Locale } = {}) {
  const copy = COPY[locale].hero;
  return (
    <section id="top" aria-labelledby="hero-title" className="hero relative isolate overflow-clip border-b border-rule">
      <HeroDarkroom />
      <Grain />
      <RegistrationMarks className="top-16 sm:top-20" />

      <div className="relative z-10 mx-auto max-w-6xl px-4 pt-28 text-center sm:px-6 sm:pt-32 lg:pt-24">
        <p
          className="dev-emerge inline-flex items-center gap-2 rounded-full border border-rule bg-paper/70 px-3 py-1.5 font-mono text-[11px] uppercase tracking-[0.18em] text-muted"
          style={at(0.9)}
        >
          <span aria-hidden="true" className="size-2 rounded-full bg-signal-paper" />
          {APP_STORE_LIVE ? copy.available : copy.soon}
        </p>

        <h1
          id="hero-title"
          className="mx-auto mt-6 font-display text-[clamp(3rem,0.4rem+8vw,7.25rem)] leading-[0.86] font-black tracking-[-0.05em] text-balance text-ink"
        >
          <span className="dev-emerge inline-block" style={at(0.86)}>
            {copy.title[0]}
          </span>{" "}
          <span className="dev-emerge inline-block" style={at(1.0)}>
            {copy.title[1]}
          </span>
        </h1>

        <p
          className="dev-emerge mx-auto mt-6 max-w-[36ch] text-[17px] leading-relaxed text-muted sm:mt-7 sm:max-w-[46ch] sm:text-xl"
          style={at(1.12)}
        >
          {copy.lead}
        </p>

        <div className="mt-7 flex flex-col items-center justify-center gap-x-9 gap-y-5 sm:mt-8 sm:flex-row">
          {/* The badge does not wait for the print to develop: a fade alone, fully visible at 0.6 s (globals.css). */}
          <div className="dev-badge flex flex-col items-center gap-4">
            <AppStoreBadge locale={locale} height={48} placement="hero" />
            {copy.storeNote && <p className="max-w-[32ch] text-[13px] leading-snug text-muted">{copy.storeNote}</p>}
          </div>
          <a
            href="#score"
            className="dev-emerge focus-ring rounded-sm text-[15px] font-medium text-ink underline decoration-rule decoration-2 underline-offset-[6px] transition-colors hover:decoration-ink"
            style={at(1.22)}
          >
            {copy.scoreLink}
          </a>
        </div>

        <ul
          className="dev-emerge mx-auto mt-7 flex max-w-sm flex-wrap items-center justify-center gap-x-6 gap-y-2 text-[15px] text-ink sm:mt-8 sm:max-w-none"
          style={at(1.32)}
        >
          {copy.bullets.map((bullet) => (
            <li key={bullet} className="flex items-center gap-2.5">
              <span aria-hidden="true" className="size-1.5 rounded-full bg-ink" />
              {bullet}
            </li>
          ))}
        </ul>
      </div>

      <div className="relative z-0 mt-8 sm:mt-10">
        <HeroTrace />
      </div>
      <div className="relative z-10">
        <PhoneFan locale={locale} />
      </div>
    </section>
  );
}

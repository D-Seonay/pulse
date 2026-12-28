import { AppStoreBadge } from "@/components/AppStoreBadge";
import type { Locale } from "@/lib/i18n";
import { exerciseName, isTimedExercise } from "@/lib/shared-program/exercises";
import type { SharedExercise, SharedExerciseSource, SharedProgram } from "@/lib/shared-program/program";
import { appLinkFor } from "@/lib/shared-program/read";
import {
  daysInWeekOrder,
  exerciseVolume,
  runSummary,
  scheduleLabel,
  sessionsPerWeek,
  sessionsPerWeekText,
  supersetLabels,
  weekdaysOf,
} from "@/lib/shared-program/text";
import { SHARED_PROGRAM_COPY } from "./copy";
import type { ShareLinkState } from "./useShareLink";

const link =
  "focus-ring rounded-sm font-medium underline decoration-rule decoration-2 underline-offset-[5px] transition-colors hover:decoration-ink";

/** A name comes from the link: eighty characters without a space must wrap instead of widening the page. */
const wraps = "[overflow-wrap:anywhere]";

/** The name of an exercise and whether it is counted in time; « Autre exercice » for one this site cannot name. */
function described(source: SharedExerciseSource, locale: Locale): { name: string; timed: boolean } {
  const unknown = { name: SHARED_PROGRAM_COPY[locale].otherExercise, timed: false };
  if (source.kind === "custom") return { name: source.name, timed: source.timed };
  if (source.kind === "unknown") return unknown;
  const name = exerciseName(source.id, locale);
  return name === null ? unknown : { name, timed: isTimedExercise(source.id) };
}

/**
 * The week as seven dots, Monday first: a full dot for a training day, a speck for a rest day. A drawing only: the
 * weekdays of each day are written out in the list below.
 */
function Week({ week, locale }: { week: SharedProgram["week"]; locale: Locale }) {
  const initials = SHARED_PROGRAM_COPY[locale].weekdayInitials;
  return (
    <ol aria-hidden="true" className="mt-7 grid max-w-[19rem] grid-cols-7">
      {week.map((entry, weekday) => (
        <li key={weekday} data-weekday={weekday} data-training={entry !== null} className="grid justify-items-start gap-2.5">
          <span className="w-4 text-center font-mono text-[11px] text-muted">{initials[weekday]}</span>
          <span className="grid size-4 place-items-center">
            <span className={entry === null ? "size-1 rounded-full bg-ink/35" : "size-4 rounded-full bg-ink"} />
          </span>
        </li>
      ))}
    </ol>
  );
}

function Exercises({ exercises, locale }: { exercises: SharedExercise[]; locale: Locale }) {
  if (exercises.length === 0) return <p className="text-[16px] text-muted">{SHARED_PROGRAM_COPY[locale].noExercises}</p>;
  const markers = supersetLabels(exercises.map((exercise) => exercise.supersetGroup));
  return (
    <ol>
      {exercises.map((exercise, position) => {
        const { name, timed } = described(exercise.source, locale);
        return (
          <li
            key={position}
            className="flex items-baseline justify-between gap-5 border-b border-rule/70 py-3 first:pt-0 last:border-b-0 last:pb-0"
          >
            <span className="flex min-w-0 items-baseline gap-2.5 text-[16px] leading-snug">
              {markers[position] ? (
                <span className="shrink-0 rounded-[5px] border border-ink/25 px-1.5 py-px font-mono text-[11px] tracking-[0.04em] text-ink/80">
                  {markers[position]}
                </span>
              ) : null}
              <span className={wraps}>{name}</span>
            </span>
            <span className="shrink-0 font-mono text-[14px] whitespace-nowrap text-ink/80 tabular-nums">
              {exerciseVolume(exercise, timed, locale)}
            </span>
          </li>
        );
      })}
    </ol>
  );
}

/** One day of the program: when it is trained, its name, then its exercises or its run. */
function Day({ program, index, locale }: { program: SharedProgram; index: number; locale: Locale }) {
  const day = program.days[index];
  const id = `shared-program-day-${index}`;
  return (
    <section
      aria-labelledby={id}
      className="grid gap-5 border-t border-rule py-8 first:border-t-0 lg:grid-cols-[minmax(0,4fr)_minmax(0,8fr)] lg:gap-12 lg:py-10"
    >
      {/* Read in one go, « Lundi, vendredi · Haut »: the dot is for a screen reader, the page sets the two on two lines. */}
      <h2 id={id}>
        <span className="block font-mono text-[11px] tracking-[0.18em] text-muted uppercase">
          {scheduleLabel(weekdaysOf(program, index), locale)}
        </span>{" "}
        <span className="sr-only">·</span>{" "}
        <span
          className={`mt-2 block font-display text-[1.6rem] leading-[1.05] font-black tracking-[-0.035em] sm:text-[1.9rem] ${wraps}`}
        >
          {day.name || SHARED_PROGRAM_COPY[locale].workout}
        </span>
      </h2>
      <div className="lg:pt-1">
        {day.kind === "run" ? (
          <p className="text-[16px] leading-snug">{runSummary(day, locale)}</p>
        ) : (
          <Exercises exercises={day.exercises} locale={locale} />
        )}
      </div>
    </section>
  );
}

/**
 * The page of a shared program, under the nav: what the link carries, and the two ways to get it into the app.
 * The heading, the App Store badge and the line about tapping the link again are what the server sends, before the
 * browser has read anything: the program and the link to the app come under and beside them, without moving them.
 * Names from the link are printed as text.
 */
export function SharedProgramView({
  locale,
  fragment,
  outcome,
}: {
  locale: Locale;
  /** What follows `#` in the address. */
  fragment: string;
  outcome: ShareLinkState;
}) {
  const copy = SHARED_PROGRAM_COPY[locale];
  const program = outcome.kind === "program" ? outcome.program : null;
  // The app may read what this page cannot: a link from a newer version, or any link in a browser that cannot inflate.
  const opensInApp = outcome.kind === "program" || outcome.kind === "newer" || outcome.kind === "unsupported";
  const message = outcome.kind === "program" || outcome.kind === "loading" ? null : copy[outcome.kind];
  // Tapping again a link that cannot be read adds nothing: the page does not promise it.
  const tapAgain = outcome.kind !== "unreadable";
  const sessions = program ? sessionsPerWeekText(sessionsPerWeek(program), locale) : null;

  return (
    <div className="relative mx-auto max-w-6xl px-4 pt-32 pb-20 sm:px-6 sm:pt-40 sm:pb-28">
      <h1 className="font-display text-[clamp(2.75rem,0.5rem+7vw,5.5rem)] leading-[0.88] font-black tracking-[-0.05em] text-balance">
        {copy.heading}
      </h1>

      <div className="mt-8 grid gap-8 sm:mt-10 lg:grid-cols-[minmax(0,7fr)_minmax(0,5fr)] lg:gap-16">
        {/* Its height is kept while the link is read, so the badge under it does not move when the program appears. */}
        <div role="status" className="min-h-[8.75rem] max-w-[44ch]">
          {program ? (
            <>
              <p className={`text-[1.5rem] leading-tight font-semibold tracking-[-0.02em] sm:text-[1.75rem] ${wraps}`}>
                {program.name || copy.receivedProgram}
              </p>
              {sessions ? <p className="mt-1.5 text-[17px] text-muted">{sessions}</p> : null}
              {sessions ? <Week week={program.week} locale={locale} /> : null}
            </>
          ) : null}
          {message ? <p className="text-[17px] leading-relaxed text-ink/90 sm:text-lg">{message}</p> : null}
        </div>

        <div className="self-start rounded-[18px] border border-ink/15 bg-card p-6 sm:p-7">
          <AppStoreBadge locale={locale} height={56} placement="shared-program" campaign="shared-program" />
          {tapAgain ? <p className="mt-5 text-[15px] leading-relaxed text-muted">{copy.afterInstall}</p> : null}
          {opensInApp ? (
            <div className="mt-5 border-t border-rule pt-5">
              {/* No audience event here: the script would hold the click back, and nothing about it is counted. */}
              <a href={appLinkFor(fragment)} className={`${link} text-[16px]`}>
                {copy.openInApp}
              </a>
              <p className="mt-2 text-[14px] text-muted">{copy.nothingOpens}</p>
            </div>
          ) : null}
        </div>
      </div>

      {program ? (
        <>
          <div aria-hidden="true" className="legal-dots mt-12 h-3 sm:mt-16" />
          <div className="mt-4">
            {daysInWeekOrder(program).map((index) => (
              <Day key={index} program={program} index={index} locale={locale} />
            ))}
          </div>
          <div className="border-t border-rule pt-8">
            <p className="max-w-[62ch] text-[15px] leading-relaxed text-muted">{copy.inTheLink}</p>
          </div>
        </>
      ) : null}
    </div>
  );
}

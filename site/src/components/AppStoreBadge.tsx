import Image from "next/image";
import { COPY } from "@/components/sections/copy";
import { APP_STORE_LIVE, appStoreCampaignUrl, type AppStoreCampaign } from "@/lib/config";
import type { Locale } from "@/lib/i18n";

/**
 * Apple's official black badges, embedded unmodified (see site/README.md): the French one and the English one,
 * each with the width of its own artwork for a height of 40.
 */
export const BADGES: Record<Locale, { src: string; ratio: number }> = {
  fr: { src: "/badges/app-store-fr.svg", ratio: 126.50751 / 40 },
  en: { src: "/badges/app-store-en.svg", ratio: 119.66407 / 40 },
};

export type AppStoreBadgeProps = {
  /** The language of the page: the badge artwork, its name and the App Store listing follow it. */
  locale?: Locale;
  /** Defaults to APP_STORE_LIVE: a real link once Apple has approved the app. */
  live?: boolean;
  /** On-screen height in px. Apple's minimum is 40. */
  height?: 40 | 48 | 56;
  className?: string;
  /** Extra classes for the "coming soon" caption, e.g. to hide it visually in a tight nav. */
  captionClassName?: string;
  /** Where the badge sits, sent with the Umami click event to compare placements. */
  placement: "hero" | "nav" | "menu" | "cta" | "guide" | "shared-program";
  /** The App Store Connect campaign the download is counted in: « site » unless the page has its own. */
  campaign?: AppStoreCampaign;
};

/**
 * The App Store badge. Apple asks for a clear space of a quarter of the badge
 * height on every side: the wrapper pads by that much, so neighbours never
 * crowd it, and the artwork itself is never altered.
 */
export function AppStoreBadge({
  locale = "fr",
  live = APP_STORE_LIVE,
  height = 48,
  className,
  captionClassName,
  placement,
  campaign = "site",
}: AppStoreBadgeProps) {
  const badge = BADGES[locale];
  const copy = COPY[locale].badge;
  const width = Math.round(height * badge.ratio);
  const image = (
    <Image
      src={badge.src}
      alt=""
      aria-hidden="true"
      width={width}
      height={height}
      unoptimized
      className="block max-w-none"
      style={{ width, height }}
    />
  );
  const clearSpace = { padding: height / 4, margin: -height / 4 };

  if (live) {
    return (
      <a
        href={appStoreCampaignUrl(locale, campaign)}
        aria-label={copy.label}
        data-umami-event="app-store"
        data-umami-event-placement={placement}
        data-umami-event-locale={locale}
        className={[
          "focus-ring inline-flex shrink-0 rounded-[12px] [--focus-offset:-6px]",
          className,
        ]
          .filter(Boolean)
          .join(" ")}
        style={clearSpace}
      >
        {image}
      </a>
    );
  }

  return (
    <div className={["inline-flex shrink-0 items-center", className].filter(Boolean).join(" ")} style={clearSpace}>
      {/* Dimmed and inert until release: the caption says why. */}
      <span className="opacity-45" aria-hidden="true">
        {image}
      </span>
      <span
        className={[
          "font-mono text-[11px] leading-tight uppercase tracking-[0.14em] text-muted",
          captionClassName,
        ]
          .filter(Boolean)
          .join(" ")}
        style={{ marginLeft: height / 4 }}
      >
        {copy.soon}
      </span>
    </div>
  );
}

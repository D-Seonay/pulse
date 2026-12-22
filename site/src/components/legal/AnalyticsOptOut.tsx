"use client";

import { useSyncExternalStore } from "react";
import type { Locale } from "@/lib/i18n";

/**
 * Umami's tracker sends nothing while this localStorage key is set (read in the Umami tracker source;
 * docs: docs.umami.is/docs/exclude-my-own-visits). The choice applies to this site in this browser only.
 */
export const UMAMI_OPT_OUT_KEY = "umami.disabled";

type OptOutState = "counted" | "excluded" | "unavailable";

const listeners = new Set<() => void>();

function readState(): OptOutState {
  try {
    return window.localStorage.getItem(UMAMI_OPT_OUT_KEY) ? "excluded" : "counted";
  } catch {
    return "unavailable";
  }
}

function writeState(excluded: boolean) {
  try {
    if (excluded) window.localStorage.setItem(UMAMI_OPT_OUT_KEY, "1");
    else window.localStorage.removeItem(UMAMI_OPT_OUT_KEY);
  } catch {
    // Storage blocked: readState reports "unavailable" and the button is not shown.
  }
  for (const listener of listeners) listener();
}

function subscribe(listener: () => void) {
  listeners.add(listener);
  window.addEventListener("storage", listener);
  return () => {
    listeners.delete(listener);
    window.removeEventListener("storage", listener);
  };
}

const COPY = {
  fr: {
    counted: "Tes visites sont comptées dans ces statistiques.",
    excluded: "Tes visites ne sont plus comptées sur ce navigateur.",
    unavailable:
      "Ton navigateur bloque le stockage local de ce site : ce réglage ne peut pas être enregistré ici.",
    optOut: "Ne plus me compter",
    optIn: "Me compter à nouveau",
  },
  en: {
    counted: "Your visits are counted in these statistics.",
    excluded: "Your visits are no longer counted in this browser.",
    unavailable: "Your browser blocks local storage for this site, so this setting can't be saved here.",
    optOut: "Stop counting me",
    optIn: "Count me again",
  },
} as const;

/** Lets a visitor object to audience measurement, as the CNIL exemption for analytics requires. */
export function AnalyticsOptOut({ locale = "fr" }: { locale?: Locale }) {
  // null on the server and during hydration: the choice lives in the visitor's browser only.
  const state = useSyncExternalStore(subscribe, readState, () => null);
  const copy = COPY[locale];

  if (state === null) return null;

  return (
    <div className="flex flex-wrap items-center gap-x-5 gap-y-3 border-l-2 border-rule pl-4">
      <p role="status" className="text-[15px] text-muted">
        {copy[state]}
      </p>
      {state !== "unavailable" && (
        <button
          type="button"
          onClick={() => writeState(state === "counted")}
          className="focus-ring inline-flex min-h-11 items-center rounded-full border border-ink/80 px-5 text-[14px] font-medium transition-colors hover:bg-ink hover:text-paper"
        >
          {state === "counted" ? copy.optOut : copy.optIn}
        </button>
      )}
    </div>
  );
}

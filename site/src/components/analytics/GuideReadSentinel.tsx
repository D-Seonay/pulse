"use client";

import { useEffect, useRef } from "react";
import { trackEvent } from "@/lib/analytics";
import type { Locale } from "@/lib/i18n";

/**
 * Placed at the end of a guide: sends `guide-read` once, when the visitor scrolls down to it.
 */
export function GuideReadSentinel({ guide, locale }: { guide: string; locale: Locale }) {
  const ref = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const element = ref.current;
    if (!element || typeof IntersectionObserver === "undefined") return;
    const observer = new IntersectionObserver((entries) => {
      if (!entries.some((entry) => entry.isIntersecting)) return;
      observer.disconnect();
      trackEvent("guide-read", { guide, locale });
    });
    observer.observe(element);
    return () => observer.disconnect();
  }, [guide, locale]);

  return <div ref={ref} aria-hidden="true" data-guide-end="" className="h-px" />;
}

"use client";

import { useEffect } from "react";
import { trackEvent } from "@/lib/analytics";

/** The attribute that names a section for `section-view` (e.g. `data-track-section="features"`). */
export const TRACK_SECTION_ATTRIBUTE = "data-track-section";

/**
 * Sends `section-view` once per page view for each element carrying `data-track-section`, when it reaches the upper
 * half of the viewport. One IntersectionObserver for all of them; each element is dropped once seen, so the
 * observer costs nothing on the main thread while the visitor interacts.
 */
export function SectionViews() {
  useEffect(() => {
    if (typeof IntersectionObserver === "undefined") return;
    const observer = new IntersectionObserver(
      (entries) => {
        for (const entry of entries) {
          if (!entry.isIntersecting) continue;
          observer.unobserve(entry.target);
          const section = entry.target.getAttribute(TRACK_SECTION_ATTRIBUTE);
          if (section) trackEvent("section-view", { section });
        }
      },
      // The bottom of the observed area is the middle of the viewport: a section counts once it reaches it.
      { rootMargin: "0px 0px -50% 0px" },
    );
    for (const element of document.querySelectorAll(`[${TRACK_SECTION_ATTRIBUTE}]`)) observer.observe(element);
    return () => observer.disconnect();
  }, []);

  return null;
}

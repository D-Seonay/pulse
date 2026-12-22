"use client";

import { useEffect } from "react";
import { HOME_SECTIONS, track, type HomeSection } from "@/lib/analytics";

/**
 * The home page funnel: sends `section-view` the first time each section reaches the middle band of the viewport,
 * once per section per page load. Renders nothing.
 */
export function SectionViews() {
  useEffect(() => {
    if (typeof IntersectionObserver === "undefined") return;
    const seen = new Set<HomeSection>();
    const observer = new IntersectionObserver(
      (entries) => {
        for (const entry of entries) {
          if (!entry.isIntersecting) continue;
          const section = HOME_SECTIONS[entry.target.id as keyof typeof HOME_SECTIONS];
          observer.unobserve(entry.target);
          if (!section || seen.has(section)) continue;
          seen.add(section);
          track("section-view", { section });
        }
      },
      // A section counts once it crosses the middle third of the screen, not when its edge peeks in.
      { rootMargin: "-33% 0px -33% 0px" },
    );
    for (const id of Object.keys(HOME_SECTIONS)) {
      const element = document.getElementById(id);
      if (element) observer.observe(element);
    }
    return () => observer.disconnect();
  }, []);
  return null;
}

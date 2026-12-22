"use client";

import { usePathname } from "next/navigation";
import { useEffect } from "react";
import { pageKind, SCROLL_DEPTHS, scrollDepthPercent, trackEvent } from "@/lib/analytics";

/**
 * Sends `scroll-depth` once per depth (50 and 90 % of the page) and per page view, with the kind of page. Rendered once
 * in the document: the pathname re-arms it after a client-side navigation. The passive scroll listener measures at
 * most once per frame and goes away once both depths are reached. A page too short to scroll reports nothing.
 */
export function ScrollDepth() {
  const pathname = usePathname();

  useEffect(() => {
    const page = pageKind(window.location.pathname);
    const pending: number[] = [...SCROLL_DEPTHS];
    let frame = 0;

    const measure = () => {
      frame = 0;
      const depth = scrollDepthPercent(window.scrollY, window.innerHeight, document.documentElement.scrollHeight);
      while (pending.length > 0 && depth >= pending[0]) {
        trackEvent("scroll-depth", { depth: pending.shift()!, page });
      }
      if (pending.length === 0) window.removeEventListener("scroll", onScroll);
    };
    const onScroll = () => {
      if (frame === 0) frame = window.requestAnimationFrame(measure);
    };

    window.addEventListener("scroll", onScroll, { passive: true });
    return () => {
      window.removeEventListener("scroll", onScroll);
      if (frame !== 0) window.cancelAnimationFrame(frame);
    };
  }, [pathname]);

  return null;
}

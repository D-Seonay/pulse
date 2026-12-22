"use client";

import { useEffect } from "react";
import { SCROLL_DEPTHS, track, type ScrollDepth as Depth } from "@/lib/analytics";

/** How far down the page the bottom of the screen has been, in percent of the page's height. */
export function reachedDepths(scrollBottom: number, pageHeight: number): Depth[] {
  if (pageHeight <= 0) return [];
  // A couple of pixels of slack: the bottom of the page is rarely reached to the exact pixel.
  return SCROLL_DEPTHS.filter((depth) => scrollBottom + 2 >= (pageHeight * depth) / 100);
}

/** Sends `scroll-depth` at 25, 50, 75 and 100 % of the page, each once per page load, after the visitor scrolls. */
export function ScrollDepth() {
  useEffect(() => {
    const sent = new Set<Depth>();
    let frame = 0;
    const measure = () => {
      frame = 0;
      const root = document.documentElement;
      for (const depth of reachedDepths(window.scrollY + window.innerHeight, root.scrollHeight)) {
        if (sent.has(depth)) continue;
        sent.add(depth);
        track("scroll-depth", { depth });
      }
      if (sent.size === SCROLL_DEPTHS.length) window.removeEventListener("scroll", onScroll);
    };
    const onScroll = () => {
      if (!frame) frame = window.requestAnimationFrame(measure);
    };
    window.addEventListener("scroll", onScroll, { passive: true });
    return () => {
      window.removeEventListener("scroll", onScroll);
      if (frame) window.cancelAnimationFrame(frame);
    };
  }, []);
  return null;
}

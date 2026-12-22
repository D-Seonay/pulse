"use client";

import { useEffect, useRef } from "react";
import { track, type AnalyticsEventName, type AnalyticsEvents } from "@/lib/analytics";

/**
 * An invisible marker that sends an event the first time it scrolls into view, once per page load. Placed at the
 * end of a guide, it tells how many visitors read it to the end.
 */
export function SeenOnce<Name extends AnalyticsEventName>({
  event,
  eventData,
}: {
  event: Name;
  eventData: AnalyticsEvents[Name];
}) {
  const ref = useRef<HTMLDivElement>(null);
  const payload = useRef({ event, eventData });

  useEffect(() => {
    const element = ref.current;
    if (!element || typeof IntersectionObserver === "undefined") return;
    const observer = new IntersectionObserver((entries) => {
      if (!entries.some((entry) => entry.isIntersecting)) return;
      observer.disconnect();
      track(payload.current.event, payload.current.eventData);
    });
    observer.observe(element);
    return () => observer.disconnect();
  }, []);

  return <div ref={ref} aria-hidden="true" className="h-px" />;
}

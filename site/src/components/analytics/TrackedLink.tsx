"use client";

import Link from "next/link";
import type { ComponentProps } from "react";
import { type AnalyticsEvent, type EventData, trackEvent } from "@/lib/analytics";

type TrackedLinkProps = ComponentProps<typeof Link> & { event: AnalyticsEvent; eventData?: EventData };

/**
 * A Next.js link that sends an Umami event when clicked, without `data-umami-event`: Umami's own click handling can
 * cancel the click and reload the page, which would break client-side navigation. Server components can use it.
 */
export function TrackedLink({ event, eventData, onClick, ...props }: TrackedLinkProps) {
  return (
    <Link
      {...props}
      onClick={(clickEvent) => {
        trackEvent(event, eventData);
        onClick?.(clickEvent);
      }}
    />
  );
}

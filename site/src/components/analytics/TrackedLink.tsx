"use client";

import Link from "next/link";
import type { ComponentProps } from "react";
import { track, type AnalyticsEventName, type AnalyticsEvents } from "@/lib/analytics";

type TrackedLinkProps<Name extends AnalyticsEventName> = ComponentProps<typeof Link> & {
  event: Name;
  eventData: AnalyticsEvents[Name];
};

/**
 * A Next.js `<Link>` that sends an Umami event on click and keeps the client-side navigation (the tracker's own
 * `data-umami-event` click handler would cancel it and reload the page).
 */
export function TrackedLink<Name extends AnalyticsEventName>({
  event,
  eventData,
  onClick,
  ...props
}: TrackedLinkProps<Name>) {
  return (
    <Link
      {...props}
      onClick={(clickEvent) => {
        onClick?.(clickEvent);
        track(event, eventData);
      }}
    />
  );
}

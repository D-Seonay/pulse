"use client";

import { useEffect } from "react";
import { track } from "@/lib/analytics";

/** Sends `not-found` with the address that was asked for: the 404 page is not told which one it is. */
export function NotFoundEvent() {
  useEffect(() => {
    track("not-found", { path: window.location.pathname.slice(0, 200) });
  }, []);
  return null;
}

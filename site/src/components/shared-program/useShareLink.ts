"use client";

import { useEffect, useState, useSyncExternalStore } from "react";
import { readShareLink, type ShareLinkOutcome } from "@/lib/shared-program/read";

/** What the page knows of its link: `loading` on the server and until the browser has read the fragment. */
export type ShareLinkState = ShareLinkOutcome | { kind: "loading" };

const LOADING: ShareLinkState = { kind: "loading" };

/** The fragment changes without a page load: a second link pasted in the same tab, back and forward. */
function subscribe(onChange: () => void) {
  window.addEventListener("hashchange", onChange);
  return () => window.removeEventListener("hashchange", onChange);
}

const fragmentOfTheAddress = () => window.location.hash.slice(1);
/** The server never sees a fragment: the browser does not send it. */
const noFragmentOnTheServer = () => null;

/**
 * The link of a shared program, read from the address of the page: what follows `#`, and what it holds. The fragment
 * stays in the browser: it is read here, never sent, never stored.
 */
export function useShareLink(): { fragment: string; outcome: ShareLinkState } {
  const fragment = useSyncExternalStore(subscribe, fragmentOfTheAddress, noFragmentOnTheServer);
  const [read, setRead] = useState<{ fragment: string; outcome: ShareLinkOutcome } | null>(null);

  useEffect(() => {
    if (fragment === null) return;
    let current = true;
    // readShareLink never rejects: every failure is an outcome.
    void readShareLink(fragment, window.location.href.length).then((outcome) => {
      if (current) setRead({ fragment, outcome });
    });
    return () => {
      current = false;
    };
  }, [fragment]);

  // What was read from an earlier fragment says nothing of the one in the address now.
  return { fragment: fragment ?? "", outcome: read && read.fragment === fragment ? read.outcome : LOADING };
}

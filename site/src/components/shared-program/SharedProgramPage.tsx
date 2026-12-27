"use client";

import { useRef, type MouseEvent } from "react";
import { Footer } from "@/components/sections/Footer";
import { Nav } from "@/components/sections/Nav";
import { Grain } from "@/components/visual/Grain";
import { HOME_PATH, SHARED_PROGRAM_PATH, type Locale } from "@/lib/i18n";
import { SharedProgramView } from "./SharedProgramView";
import { useShareLink } from "./useShareLink";

/**
 * The page a shared program link leads to (/p, /en/p), for someone who does not have Pulse or whose browser kept the
 * link. The program is in the address, after `#`: the browser reads it there and nothing is fetched with it.
 * The link to the other language keeps the program, and the badges of the nav count in the same App Store campaign
 * as the one of the page. Nothing on the page may write another fragment in the address: the skip link of the nav
 * moves the focus to the content without its jump to `#contenu`, which would replace the program.
 */
export function SharedProgramPage({ locale }: { locale: Locale }) {
  const { fragment, outcome } = useShareLink();
  const content = useRef<HTMLElement>(null);
  const skipToContent = (event: MouseEvent<HTMLAnchorElement>) => {
    event.preventDefault();
    content.current?.focus();
  };
  const other: Locale = locale === "fr" ? "en" : "fr";
  const otherLanguageHref = fragment === "" ? SHARED_PROGRAM_PATH[other] : `${SHARED_PROGRAM_PATH[other]}#${fragment}`;
  return (
    <>
      <Nav
        anchorBase={HOME_PATH[locale]}
        locale={locale}
        otherLanguageHref={otherLanguageHref}
        campaign="shared-program"
        onSkip={skipToContent}
      />
      {/* Focusable by the skip link only (tabIndex -1), and without a ring around the whole content. */}
      <main ref={content} id="contenu" tabIndex={-1} className="relative isolate flex-1 overflow-clip outline-none">
        <Grain />
        <SharedProgramView locale={locale} fragment={fragment} outcome={outcome} />
      </main>
      <Footer anchorBase={HOME_PATH[locale]} locale={locale} otherLanguageHref={otherLanguageHref} />
    </>
  );
}

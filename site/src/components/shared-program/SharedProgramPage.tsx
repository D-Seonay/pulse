"use client";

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
 * as the one of the page.
 */
export function SharedProgramPage({ locale }: { locale: Locale }) {
  const { fragment, outcome } = useShareLink();
  const other: Locale = locale === "fr" ? "en" : "fr";
  const otherLanguageHref = fragment === "" ? SHARED_PROGRAM_PATH[other] : `${SHARED_PROGRAM_PATH[other]}#${fragment}`;
  return (
    <>
      <Nav anchorBase={HOME_PATH[locale]} locale={locale} otherLanguageHref={otherLanguageHref} campaign="shared-program" />
      <main id="contenu" className="relative isolate flex-1 overflow-clip">
        <Grain />
        <SharedProgramView locale={locale} fragment={fragment} outcome={outcome} />
      </main>
      <Footer anchorBase={HOME_PATH[locale]} locale={locale} otherLanguageHref={otherLanguageHref} />
    </>
  );
}

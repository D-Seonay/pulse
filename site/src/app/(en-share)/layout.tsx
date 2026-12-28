import type { Metadata } from "next";
import { SiteDocument } from "@/components/SiteDocument";
import { rootMetadata } from "@/lib/site-metadata";

export const metadata: Metadata = rootMetadata("en", { smartAppBanner: false });

/**
 * The root layout of the English page of a shared program (/en/p). It has a root layout of its own, and not the one of
 * the other English pages, to load the audience script without its error reports: the address of this page holds a
 * program, and the message of an error could quote it.
 */
export default function EnglishShareLayout({ children }: { children: React.ReactNode }) {
  return (
    <SiteDocument locale="en" errorReports={false}>
      {children}
    </SiteDocument>
  );
}

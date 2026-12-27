import type { Metadata } from "next";
import { SiteDocument } from "@/components/SiteDocument";
import { rootMetadata } from "@/lib/site-metadata";

export const metadata: Metadata = rootMetadata("fr", { smartAppBanner: false });

/**
 * The root layout of the French page of a shared program (/p). It has a root layout of its own, and not the one of
 * the other French pages, to load the audience script without its error reports: the address of this page holds a
 * program, and the message of an error could quote it.
 */
export default function FrenchShareLayout({ children }: { children: React.ReactNode }) {
  return (
    <SiteDocument locale="fr" errorReports={false}>
      {children}
    </SiteDocument>
  );
}

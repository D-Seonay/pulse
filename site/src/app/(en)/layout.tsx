import type { Metadata } from "next";
import { SiteDocument } from "@/components/SiteDocument";
import { rootMetadata } from "@/lib/site-metadata";

export const metadata: Metadata = rootMetadata("en");

/** La mise en page racine des pages anglaises (/en) : le même document, avec `lang="en"`. */
export default function EnglishLayout({ children }: { children: React.ReactNode }) {
  return <SiteDocument locale="en">{children}</SiteDocument>;
}

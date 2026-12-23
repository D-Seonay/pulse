import type { Metadata } from "next";
import { SiteDocument } from "@/components/SiteDocument";
import { rootMetadata } from "@/lib/site-metadata";

export const metadata: Metadata = rootMetadata("en");

/** The root layout of the English pages (/en): the same document, with `lang="en"`. */
export default function EnglishLayout({ children }: { children: React.ReactNode }) {
  return <SiteDocument locale="en">{children}</SiteDocument>;
}

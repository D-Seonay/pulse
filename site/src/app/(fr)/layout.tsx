import type { Metadata } from "next";
import { SiteDocument } from "@/components/SiteDocument";
import { rootMetadata } from "@/lib/site-metadata";

export const metadata: Metadata = rootMetadata("fr");

/** The root layout of the French pages: the home page and the legal notice. */
export default function FrenchLayout({ children }: { children: React.ReactNode }) {
  return <SiteDocument locale="fr">{children}</SiteDocument>;
}

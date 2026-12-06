import type { Metadata } from "next";
import { SiteDocument } from "@/components/SiteDocument";
import { rootMetadata } from "@/lib/site-metadata";

export const metadata: Metadata = rootMetadata("fr");

/** La mise en page racine des pages françaises : l'accueil et les mentions légales. */
export default function FrenchLayout({ children }: { children: React.ReactNode }) {
  return <SiteDocument locale="fr">{children}</SiteDocument>;
}

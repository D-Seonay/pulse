import type { Metadata } from "next";
import { HomePage } from "@/components/HomePage";
import { homeAlternates } from "@/lib/site-metadata";

export const metadata: Metadata = { alternates: homeAlternates("en") };

/** La version anglaise de l'accueil : pulserecovery.app/en. */
export default function EnglishHome() {
  return <HomePage locale="en" />;
}

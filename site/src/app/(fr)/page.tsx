import type { Metadata } from "next";
import { HomePage } from "@/components/HomePage";
import { homeAlternates } from "@/lib/site-metadata";

export const metadata: Metadata = { alternates: homeAlternates("fr") };

export default function Home() {
  return <HomePage locale="fr" />;
}

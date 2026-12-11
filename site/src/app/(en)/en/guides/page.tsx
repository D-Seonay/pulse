import type { Metadata } from "next";
import { GuidesIndex } from "@/components/guides/GuidesIndex";
import { guidesIndexMetadata } from "@/lib/guide-seo";

export const metadata: Metadata = guidesIndexMetadata("en");

export default function GuidesPage() {
  return <GuidesIndex locale="en" />;
}

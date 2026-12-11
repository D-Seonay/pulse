import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { GuideArticle } from "@/components/guides/GuideArticle";
import { GUIDES_BY_LOCALE, guideBySlug } from "@/guides";
import { guideMetadata } from "@/lib/guide-seo";

type Props = { params: Promise<{ slug: string }> };

/** Chaque guide est rendu au build ; une adresse inconnue répond 404 (src/proxy.ts). */
export function generateStaticParams() {
  return GUIDES_BY_LOCALE.en.map((guide) => ({ slug: guide.slug }));
}

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const guide = guideBySlug((await params).slug, "en");
  return guide ? guideMetadata(guide) : {};
}

export default async function GuidePage({ params }: Props) {
  const guide = guideBySlug((await params).slug, "en");
  if (!guide) notFound();
  return <GuideArticle guide={guide} />;
}

import { Archivo, Inter, JetBrains_Mono } from "next/font/google";
import Script from "next/script";
import { analyticsEnabled, SITE_URL, UMAMI_SCRIPT_URL, UMAMI_WEBSITE_ID } from "@/lib/config";
import type { Locale } from "@/lib/i18n";
import "@/app/globals.css";

/*
 * Inter et JetBrains Mono ne servent qu'en repli de SF Pro et SF Mono (globals.css, --font-sans et --font-mono) :
 * sans préchargement, un appareil Apple ne les télécharge pas, et les autres les chargent dès que le texte s'affiche.
 */
const sans = Inter({
  variable: "--font-inter",
  subsets: ["latin"],
  preload: false,
});

const display = Archivo({
  variable: "--font-archivo",
  subsets: ["latin"],
  weight: ["800", "900"],
});

const mono = JetBrains_Mono({
  variable: "--font-jetbrains-mono",
  subsets: ["latin"],
  preload: false,
});

/**
 * Le document commun aux deux langues : `<html lang>`, les polices, la feuille de style et la mesure d'audience.
 * The tracker tags every page view and event with the page's language (`data-tag`, to split fr and en) and sends
 * each page's Core Web Vitals (`data-performance`: LCP, INP, CLS, FCP, TTFB).
 * Chaque langue a sa mise en page racine (`app/(fr)/layout.tsx`, `app/(en)/layout.tsx`), seule façon de servir un
 * attribut `lang` juste dans le HTML de chaque page ; la page 404 l'utilise aussi (`app/global-not-found.tsx`).
 */
export function SiteDocument({ locale, children }: { locale: Locale; children: React.ReactNode }) {
  return (
    <html lang={locale} className={`${sans.variable} ${display.variable} ${mono.variable} h-full antialiased`}>
      <body className="min-h-full flex flex-col">
        {children}
        {analyticsEnabled(process.env) && (
          <Script
            src={UMAMI_SCRIPT_URL}
            data-website-id={UMAMI_WEBSITE_ID}
            data-domains={new URL(SITE_URL).hostname}
            data-tag={locale}
            data-performance="true"
            strategy="afterInteractive"
          />
        )}
      </body>
    </html>
  );
}

import { Archivo, Inter, JetBrains_Mono } from "next/font/google";
import Script from "next/script";
import { analyticsEnabled, SITE_URL, UMAMI_SCRIPT_URL, UMAMI_WEBSITE_ID } from "@/lib/config";
import type { Locale } from "@/lib/i18n";
import "@/app/globals.css";

const sans = Inter({
  variable: "--font-inter",
  subsets: ["latin"],
});

const display = Archivo({
  variable: "--font-archivo",
  subsets: ["latin"],
  weight: ["800", "900"],
});

const mono = JetBrains_Mono({
  variable: "--font-jetbrains-mono",
  subsets: ["latin"],
});

/**
 * Le document commun aux deux langues : `<html lang>`, les polices, la feuille de style et la mesure d'audience.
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
            strategy="afterInteractive"
          />
        )}
      </body>
    </html>
  );
}

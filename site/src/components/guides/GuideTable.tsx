import type { ReactNode } from "react";

/**
 * Un tableau de guide. Sur un téléphone, il défile seul à l'horizontale (globals.css, `.guide-table`) : la boîte qui
 * défile est une région nommée par la légende du tableau et atteignable au clavier, pour la faire défiler aux flèches,
 * comme la planche contact (ContactSheet).
 */
export function GuideTable({ caption, children }: { caption: string; children: ReactNode }) {
  return (
    <div role="region" aria-label={caption} tabIndex={0} className="guide-table focus-ring">
      <table>
        <caption>{caption}</caption>
        {children}
      </table>
    </div>
  );
}

import type { ReactNode } from "react";

/**
 * A guide table. On a phone, it scrolls horizontally on its own (globals.css, `.guide-table`): the scrolling box
 * is a region named by the table's caption and reachable from the keyboard, so the arrow keys can scroll it,
 * like the contact sheet (ContactSheet).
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

import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import { APP_STORE_LIVE } from "@/lib/config";
import { Nav } from "./Nav";

/** The App Store badges of the nav: the one of the bar and the one of the folded menu. */
const badges = () => screen.getAllByRole("link", { name: "Télécharger Pulse dans l'App Store", hidden: true });

describe.runIf(APP_STORE_LIVE)("Nav badges", () => {
  afterEach(cleanup);

  it("count in the site campaign by default", () => {
    render(<Nav />);
    expect(badges()).toHaveLength(2);
    for (const badge of badges()) expect(badge.getAttribute("href")).toContain("&ct=site&");
  });

  it("count in the campaign of the page that asks for another one", () => {
    render(<Nav campaign="shared-program" />);
    expect(badges()).toHaveLength(2);
    for (const badge of badges()) expect(badge.getAttribute("href")).toContain("&ct=shared-program&");
    expect(badges().map((badge) => badge.getAttribute("data-umami-event-placement"))).toEqual(["nav", "menu"]);
  });
});

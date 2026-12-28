import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import type { MouseEvent } from "react";
import { afterEach, describe, expect, it, vi } from "vitest";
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

/** jsdom follows a link one task after the click: long enough for the address to have changed, if it does. */
const afterTheJump = () => new Promise((resolve) => setTimeout(resolve, 20));

describe("Nav skip link", () => {
  afterEach(() => {
    cleanup();
    window.history.replaceState(null, "", "/");
  });

  it("jumps to the content of the page", async () => {
    render(<Nav />);
    fireEvent.click(screen.getByRole("link", { name: "Aller au contenu" }));
    await afterTheJump();
    expect(window.location.hash).toBe("#contenu");
  });

  it("leaves the jump to a page whose address must keep its fragment", async () => {
    window.history.replaceState(null, "", "/#kept");
    const onSkip = vi.fn((event: MouseEvent<HTMLAnchorElement>) => event.preventDefault());
    render(<Nav onSkip={onSkip} />);
    fireEvent.click(screen.getByRole("link", { name: "Aller au contenu" }));
    await afterTheJump();
    expect(onSkip).toHaveBeenCalledTimes(1);
    expect(window.location.hash).toBe("#kept");
    // The other links of the nav are not its business.
    fireEvent.click(screen.getByRole("link", { name: "Pulse" }));
    await afterTheJump();
    expect(onSkip).toHaveBeenCalledTimes(1);
    expect(window.location.hash).toBe("#top");
  });
});

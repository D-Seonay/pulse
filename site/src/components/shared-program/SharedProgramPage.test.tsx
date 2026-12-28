import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { APP_STORE_LIVE } from "@/lib/config";
import { EXAMPLE_FRAGMENT, fragmentFor, programOfJsonBytes, storedFragmentFor } from "@/lib/shared-program/testing";
import { SharedProgramPage } from "./SharedProgramPage";

const TITLE = "Un programme partagé | Pulse";

/** The links to the page in the other language: the bar and the folded menu of the nav, and the footer. */
const languageLinks = (name: string) =>
  screen.getAllByRole("link", { name, hidden: true }).map((link) => link.getAttribute("href"));

function open(fragment: string) {
  window.location.hash = fragment;
}

beforeEach(() => {
  document.title = TITLE;
});

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
  window.history.replaceState(null, "", "/");
});

describe("the page of a shared program", () => {
  it("shows the program of its address", async () => {
    open(EXAMPLE_FRAGMENT);
    render(<SharedProgramPage locale="fr" />);
    expect(await screen.findByText("Haut / Bas")).toBeInTheDocument();
    expect(screen.getByText("4 séances par semaine")).toBeInTheDocument();
    expect(screen.getByRole("heading", { level: 2, name: "Lundi, vendredi · Haut" })).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "J'ai déjà Pulse : ouvrir le programme" })).toHaveAttribute(
      "href",
      `fr.seonay.pulse://program#${EXAMPLE_FRAGMENT}`,
    );
  });

  it("shows it in English on the English page", async () => {
    open(EXAMPLE_FRAGMENT);
    render(<SharedProgramPage locale="en" />);
    expect(await screen.findByText("4 workouts per week")).toBeInTheDocument();
    expect(screen.getByRole("heading", { level: 1, name: "A program shared with you" })).toBeInTheDocument();
  });

  it("is the content of the page, under the nav and above the footer", async () => {
    open(EXAMPLE_FRAGMENT);
    render(<SharedProgramPage locale="fr" />);
    const main = screen.getByRole("main");
    expect(main).toHaveAttribute("id", "contenu");
    expect(main).toContainElement(await screen.findByText("Haut / Bas"));
    expect(screen.getByRole("contentinfo")).toBeInTheDocument();
    expect(screen.getByRole("banner")).toBeInTheDocument();
  });

  it("keeps the program when the visitor changes language", async () => {
    open(EXAMPLE_FRAGMENT);
    render(<SharedProgramPage locale="fr" />);
    await screen.findByText("Haut / Bas");
    const links = [...languageLinks("English")];
    expect(links).toHaveLength(3);
    for (const href of links) expect(href).toBe(`/en/p#${EXAMPLE_FRAGMENT}`);
  });

  it("goes back to the French page with the same program", async () => {
    open(EXAMPLE_FRAGMENT);
    render(<SharedProgramPage locale="en" />);
    await screen.findByText("Haut / Bas");
    const links = [...languageLinks("Français")];
    expect(links).toHaveLength(3);
    for (const href of links) expect(href).toBe(`/p#${EXAMPLE_FRAGMENT}`);
  });

  it("links to the other page alone when its address has no program", async () => {
    render(<SharedProgramPage locale="fr" />);
    expect(await screen.findByText(/Ce lien est incomplet/)).toBeInTheDocument();
    for (const href of languageLinks("English")) expect(href).toBe("/en/p");
  });

  it("never puts the program in the title of the page, which the audience script sends", async () => {
    open(EXAMPLE_FRAGMENT);
    render(<SharedProgramPage locale="fr" />);
    await screen.findByText("Haut / Bas");
    expect(document.title).toBe(TITLE);
  });

  it("fetches nothing to show the program", async () => {
    const fetched = vi.fn(() => Promise.reject(new Error("The page must not fetch anything.")));
    const beacon = vi.fn(() => true);
    vi.stubGlobal("fetch", fetched);
    vi.stubGlobal("navigator", Object.assign(Object.create(navigator), { sendBeacon: beacon }));
    open(EXAMPLE_FRAGMENT);
    render(<SharedProgramPage locale="fr" />);
    await screen.findByText("Haut / Bas");
    expect(fetched).not.toHaveBeenCalled();
    expect(beacon).not.toHaveBeenCalled();
  });

  it("reads the new link when the address changes while the page is open", async () => {
    open(EXAMPLE_FRAGMENT);
    render(<SharedProgramPage locale="fr" />);
    await screen.findByText("Haut / Bas");

    open("v2.x");
    expect(await screen.findByText(/version plus récente de Pulse/)).toBeInTheDocument();
    expect(screen.queryByText("Haut / Bas")).toBeNull();
    expect(screen.getByRole("link", { name: "J'ai déjà Pulse : ouvrir le programme" })).toHaveAttribute(
      "href",
      "fr.seonay.pulse://program#v2.x",
    );
    for (const href of languageLinks("English")) expect(href).toBe("/en/p#v2.x");

    const other = fragmentFor({ n: "Jambes seules", w: [0, null, null, null, null, null, null], d: [{ n: "Jambes", x: [] }] });
    open(other);
    expect(await screen.findByText("Jambes seules")).toBeInTheDocument();
    expect(screen.queryByText(/version plus récente de Pulse/)).toBeNull();
    expect(screen.getByText("1 séance par semaine")).toBeInTheDocument();
  });

  it("reads a link the same way whatever the rest of the address: the other page, what an app adds to it", async () => {
    // The longest fragment a reader accepts: 7,999 characters, whatever precedes it.
    const longest = storedFragmentFor(programOfJsonBytes(5992, "Au plus long"));
    expect(longest).toHaveLength(7999);
    window.history.replaceState(null, "", `/en/p?utm_source=newsletter&utm_medium=email#${longest}`);
    render(<SharedProgramPage locale="en" />);
    expect(await screen.findByText("Au plus long")).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "I already have Pulse: open the program" })).toHaveAttribute(
      "href",
      `fr.seonay.pulse://program#${longest}`,
    );
  });

  it("keeps the program when the visitor skips to the content: the jump must not replace the link in the address", async () => {
    open(EXAMPLE_FRAGMENT);
    render(<SharedProgramPage locale="fr" />);
    await screen.findByText("Haut / Bas");

    fireEvent.click(screen.getByRole("link", { name: "Aller au contenu" }));
    // jsdom follows a link one task after the click, and the page reads the new fragment after that.
    await act(() => new Promise((resolve) => setTimeout(resolve, 20)));
    expect(window.location.hash).toBe(`#${EXAMPLE_FRAGMENT}`);
    // The keyboard goes on from the content, as it would after the jump.
    expect(screen.getByRole("main")).toHaveFocus();
    expect(screen.getByText("Haut / Bas")).toBeInTheDocument();
    for (const href of languageLinks("English")) expect(href).toBe(`/en/p#${EXAMPLE_FRAGMENT}`);
  });

  it("says a link cut short is incomplete", async () => {
    open(EXAMPLE_FRAGMENT.slice(0, 120));
    render(<SharedProgramPage locale="fr" />);
    expect(await screen.findByText(/Ce lien est incomplet/)).toBeInTheDocument();
    expect(screen.queryByRole("link", { name: "J'ai déjà Pulse : ouvrir le programme" })).toBeNull();
  });

  it("says to open the link on an iPhone in a browser that cannot inflate it", async () => {
    vi.stubGlobal("DecompressionStream", undefined);
    open(EXAMPLE_FRAGMENT);
    render(<SharedProgramPage locale="fr" />);
    expect(await screen.findByText(/Ouvre ce lien sur ton iPhone\./)).toBeInTheDocument();
    expect(screen.queryByText("Haut / Bas")).toBeNull();
    expect(screen.getByRole("link", { name: "J'ai déjà Pulse : ouvrir le programme" })).toBeInTheDocument();
  });

  it.runIf(APP_STORE_LIVE)("counts every App Store badge of the page in the campaign of shared programs", async () => {
    open(EXAMPLE_FRAGMENT);
    render(<SharedProgramPage locale="fr" />);
    await screen.findByText("Haut / Bas");
    const badges = screen.getAllByRole("link", { name: "Télécharger Pulse dans l'App Store", hidden: true });
    expect(badges).toHaveLength(3);
    for (const badge of badges) expect(badge.getAttribute("href")).toContain("&ct=shared-program&");
    expect(badges.map((badge) => badge.getAttribute("data-umami-event-placement")).sort()).toEqual([
      "menu",
      "nav",
      "shared-program",
    ]);
  });
});

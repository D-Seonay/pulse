import "@testing-library/jest-dom/vitest";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { renderToStaticMarkup } from "react-dom/server";
import { afterEach, describe, expect, it, vi } from "vitest";
import { AnalyticsOptOut, UMAMI_OPT_OUT_KEY } from "./AnalyticsOptOut";

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
  window.localStorage.clear();
});

describe("AnalyticsOptOut", () => {
  it("renders nothing on the server, since the choice lives in the browser", () => {
    expect(renderToStaticMarkup(<AnalyticsOptOut />)).toBe("");
  });

  it("stores the opt-out key Umami reads, and removes it to count the visitor again", () => {
    render(<AnalyticsOptOut />);
    expect(screen.getByRole("status")).toHaveTextContent("Tes visites sont comptées");

    fireEvent.click(screen.getByRole("button", { name: "Ne plus me compter" }));
    expect(window.localStorage.getItem(UMAMI_OPT_OUT_KEY)).toBe("1");
    expect(screen.getByRole("status")).toHaveTextContent("ne sont plus comptées");

    fireEvent.click(screen.getByRole("button", { name: "Me compter à nouveau" }));
    expect(window.localStorage.getItem(UMAMI_OPT_OUT_KEY)).toBeNull();
    expect(screen.getByRole("button", { name: "Ne plus me compter" })).toBeInTheDocument();
  });

  it("shows a choice made earlier, in English too", () => {
    window.localStorage.setItem(UMAMI_OPT_OUT_KEY, "1");
    render(<AnalyticsOptOut locale="en" />);
    expect(screen.getByRole("status")).toHaveTextContent("no longer counted");
    expect(screen.getByRole("button", { name: "Count me again" })).toBeInTheDocument();
  });

  it("says so instead of offering a button when the browser blocks local storage", () => {
    vi.spyOn(Storage.prototype, "getItem").mockImplementation(() => {
      throw new DOMException("blocked", "SecurityError");
    });
    render(<AnalyticsOptOut />);
    expect(screen.getByRole("status")).toHaveTextContent("bloque le stockage local");
    expect(screen.queryByRole("button")).not.toBeInTheDocument();
  });
});

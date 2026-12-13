import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import type { ReactNode } from "react";

vi.mock("@tanstack/react-router", () => ({
  Link: ({
    to,
    search,
    children,
    ...props
  }: {
    to: string;
    search?: Record<string, string>;
    children: ReactNode;
  }) => (
    <a href={`${to}${search?.["mode"] ? `?mode=${search["mode"]}` : ""}`} {...props}>
      {children}
    </a>
  ),
}));
vi.mock("@/components/branding/brand-logo", () => ({ BrandLogo: () => <span>Yaarzo</span> }));
vi.mock("@/components/theme/theme-provider", () => ({ ThemeIcon: () => <button>Theme</button> }));
import { YaarzoLanding } from "@/components/landing/yaarzo-landing";

afterEach(cleanup);
describe("public guest entry", () => {
  it("offers direct public Chatrooms entry without opening the mobile menu", () => {
    render(<YaarzoLanding />);
    const links = screen.getAllByRole("link", { name: "Continue as Guest" });
    expect(links).toHaveLength(2);
    for (const link of links) expect(link).toHaveAttribute("href", "/chatroom");
    expect(screen.queryByRole("navigation", { name: "Mobile navigation" })).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: "Open menu" }));
    expect(screen.getByRole("navigation", { name: "Mobile navigation" })).toBeVisible();
    expect(screen.getAllByRole("link", { name: "Continue as Guest" })).toHaveLength(2);
  });
  it("retains existing login and account creation destinations", () => {
    render(<YaarzoLanding />);
    expect(screen.getByRole("link", { name: "Sign In" })).toHaveAttribute(
      "href",
      "/account?mode=signin",
    );
    expect(screen.getByRole("link", { name: "Join Free" })).toHaveAttribute(
      "href",
      "/account?mode=signup",
    );
  });
});

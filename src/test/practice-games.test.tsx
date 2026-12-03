import { describe, expect, it } from "vitest";
import { fireEvent, render, screen } from "@testing-library/react";
import { PracticeGames } from "@/components/social/practice-games";

describe("practice games screen", () => {
  it("rolls in Snakes & Ladders and switches to Ludo", () => {
    render(<PracticeGames />);
    fireEvent.click(screen.getByRole("button", { name: /Roll for Pink/ }));
    expect(screen.getByText(/Pink rolled/)).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Ludo" }));
    expect(screen.getByText(/Pink to roll/)).toBeTruthy();
  });
});

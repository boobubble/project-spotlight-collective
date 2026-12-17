// Seat order must match client/src/theme/playerColors.ts and the board geometry.
const FOUR_SEATS = ['#FF5C66', '#3FBF7F', '#FFC247', '#4E8CFF'] as const;
const SIX_SEATS = ['#FF5C66', '#4E8CFF', '#3FBF7F', '#FFC247', '#FB8500', '#6C3CE9'] as const;

export function getLudoSeatColors(maxPlayers: number): readonly string[] {
  return maxPlayers === 6 ? SIX_SEATS : FOUR_SEATS;
}

/**
 * Give every player a distinct seat colour. A valid, unclaimed pick is kept;
 * anyone else (a colour from another game, or a duplicate) gets the first free seat.
 */
export function assignLudoSeatColors<T extends { color?: string }>(players: T[], maxPlayers: number): T[] {
  const seats = getLudoSeatColors(maxPlayers).map(color => color.toLowerCase());
  const taken = new Set<string>();
  const keeps = players.map(player => {
    const color = player.color?.toLowerCase();
    if (color && seats.includes(color) && !taken.has(color)) { taken.add(color); return true; }
    return false;
  });
  return players.map((player, index) => {
    if (keeps[index]) return player;
    const free = getLudoSeatColors(maxPlayers).find(color => !taken.has(color.toLowerCase()));
    if (!free) return player;
    taken.add(free.toLowerCase());
    return { ...player, color: free };
  });
}

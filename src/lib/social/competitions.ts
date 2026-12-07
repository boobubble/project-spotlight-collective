import type { SocialEntry, SocialProfile } from "./contracts";

/** Client-safe helpers for the Competitions hub. They only shape data the server already returned. */
export type CompetitionStatus = "live" | "upcoming" | "completed" | "draft";
export type CompetitionFilter = "all" | "live" | "upcoming" | "completed" | "mine";
export type CompetitionSort = "ending" | "newest" | "popular";

export function competitionStatus(e: SocialEntry, now: number): CompetitionStatus {
  if (e.status === "draft" || e.status === "pending") return "draft";
  if (e.status === "closed" || e.winnerId) return "completed";
  const start = e.startsAt ? Date.parse(e.startsAt) : NaN;
  const end = e.endsAt ? Date.parse(e.endsAt) : NaN;
  if (Number.isFinite(end) && now >= end) return "completed";
  if (Number.isFinite(start) && now < start) return "upcoming";
  return "live";
}

export function filterCompetitions(
  entries: SocialEntry[],
  filter: CompetitionFilter,
  search: string,
  now: number,
  participated: ReadonlySet<string> = new Set(),
) {
  const q = search.trim().toLowerCase();
  return entries.filter((e) => {
    if (e.kind !== "competition") return false;
    const s = competitionStatus(e, now);
    if (filter === "mine" ? !participated.has(e.id) : filter !== "all" && s !== filter) return false;
    if (filter === "all" && s === "draft") return false;
    return !q || `${e.title} ${e.body} ${e.category}`.toLowerCase().includes(q);
  });
}

export function sortCompetitions(entries: SocialEntry[], sort: CompetitionSort) {
  const end = (e: SocialEntry) => (e.endsAt ? Date.parse(e.endsAt) : Number.MAX_SAFE_INTEGER);
  return [...entries].sort((a, b) => {
    const d =
      sort === "ending"
        ? end(a) - end(b)
        : sort === "popular"
          ? b.votes + b.comments - (a.votes + a.comments)
          : Date.parse(b.createdAt) - Date.parse(a.createdAt);
    return d || a.id.localeCompare(b.id);
  });
}

/** Featured: the live competition closing soonest, else the next upcoming one. */
export function featuredCompetition(entries: SocialEntry[], now: number) {
  const live = sortCompetitions(
    entries.filter((e) => e.kind === "competition" && competitionStatus(e, now) === "live"),
    "ending",
  );
  if (live[0]) return live[0];
  return entries
    .filter((e) => e.kind === "competition" && competitionStatus(e, now) === "upcoming")
    .sort((a, b) => Date.parse(a.startsAt ?? "") - Date.parse(b.startsAt ?? ""))[0];
}

/** Level L starts at 250·L·(L−1) XP: 0, 500, 1500, 3000, 5000 … Derived only from ledger XP. */
export function levelStart(level: number) {
  return 250 * level * (level - 1);
}
export function levelFromXp(xp: number) {
  const safe = Math.max(0, Math.floor(xp));
  let level = 1;
  while (levelStart(level + 1) <= safe) level += 1;
  const start = levelStart(level);
  const next = levelStart(level + 1);
  return { level, xp: safe, start, next, progress: (safe - start) / (next - start) };
}

/** Rank among the server-ordered leaderboard page; null when outside the loaded page. */
export function rankOf(profiles: SocialProfile[], userId: string) {
  const i = profiles.findIndex((p) => p.id === userId);
  return i < 0 ? null : i + 1;
}

export function timeLabel(e: SocialEntry, now: number) {
  const s = competitionStatus(e, now);
  const target = s === "upcoming" ? e.startsAt : e.endsAt;
  if (s === "completed") return "Completed";
  if (!target) return "No deadline";
  const ms = Date.parse(target) - now;
  const days = Math.floor(ms / 86400000);
  const hours = Math.floor(ms / 3600000);
  const span = days >= 1 ? `${days} day${days === 1 ? "" : "s"}` : hours >= 1 ? `${hours} h` : "under an hour";
  return s === "upcoming" ? `Starts in ${span}` : `Ends in ${span}`;
}

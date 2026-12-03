import type { ChatMessage } from "./chat.functions";

// Reconcile the full loaded range, not just the newest 50 rows. This also catches
// inserts skipped by a limited newest-page response during a busy interval.
export async function readLoadedHistory(
  fetchPage: (beforeSeq: number | null) => Promise<ChatMessage[]>,
  oldestLoadedSeq: number | null,
): Promise<ChatMessage[]> {
  const rows: ChatMessage[] = [];
  let beforeSeq: number | null = null;
  while (true) {
    const page = await fetchPage(beforeSeq);
    rows.push(...page);
    const oldest = page.reduce((min, row) => Math.min(min, row.seq), Infinity);
    if (
      page.length < 50 ||
      oldestLoadedSeq === null ||
      oldest <= oldestLoadedSeq ||
      !Number.isFinite(oldest) ||
      (beforeSeq !== null && oldest >= beforeSeq)
    )
      break;
    beforeSeq = oldest;
  }
  return rows.sort((a, b) => a.seq - b.seq);
}

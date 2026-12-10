// Compare the most recent observation on each observed UTC day.
export function reviewTrend(receipts) {
  const byDay = new Map();
  for (const receipt of receipts) {
    const time = Date.parse(receipt.created_at);
    if (!Number.isFinite(time) || !Number.isSafeInteger(receipt.blocked_count) || receipt.blocked_count < 0) continue;
    const date = new Date(time).toISOString().slice(0, 10);
    if (!byDay.has(date) || byDay.get(date).time < time) byDay.set(date, { time, count: receipt.blocked_count });
  }
  const dates = [...byDay.keys()].sort().reverse();
  if (dates.length < 2) return null;
  const [latest, previous] = dates;
  return { latest, previous, change: byDay.get(latest).count - byDay.get(previous).count };
}

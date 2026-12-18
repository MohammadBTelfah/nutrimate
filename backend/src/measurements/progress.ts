export interface Point {
  date: string;
  value: number;
}

/**
 * Progress toward the target weight, from the first recorded weight in the
 * range to the latest. Plain arithmetic; null when it can't be computed.
 * 100 = target reached; negative = moved away from the target.
 */
export function weightProgress(points: Point[], target: number | null) {
  if (target == null || points.length === 0) return null;
  const start = points[0].value;
  const current = points[points.length - 1].value;
  const toGo = Math.round((current - target) * 10) / 10;
  const span = start - target;
  const percent = span === 0 ? (current === target ? 100 : null) : Math.round(((start - current) / span) * 100);
  return { start, current, target, toGoKg: toGo, percent };
}

/** All points oldest first; points from different sources on the same day are all kept. */
export function mergeSeries<T extends Point & { source: string }>(points: T[]): T[] {
  return [...points].sort((a, b) => a.date.localeCompare(b.date));
}

import { BadRequestException } from '@nestjs/common';

export const DAY_RE = /^\d{4}-\d{2}-\d{2}$/;

/**
 * Validates a client-local calendar day ("YYYY-MM-DD"). The app sends its own
 * local date so "today" matches the user's time zone. Accepts the last ~2 years
 * up to one day ahead of UTC (time zones east of UTC).
 */
export function assertDay(day: unknown, now = new Date()): string {
  if (typeof day !== 'string' || !DAY_RE.test(day)) throw new BadRequestException({ code: 'INVALID_DATE' });
  const d = new Date(`${day}T00:00:00Z`);
  if (Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== day) {
    throw new BadRequestException({ code: 'INVALID_DATE' });
  }
  const t = d.getTime();
  if (t > now.getTime() + 86_400_000 || t < now.getTime() - 750 * 86_400_000) {
    throw new BadRequestException({ code: 'INVALID_DATE' });
  }
  return day;
}

export function addDays(day: string, n: number): string {
  const d = new Date(`${day}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
}

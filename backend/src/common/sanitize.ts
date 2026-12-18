/** Strip control chars and angle brackets, collapse whitespace, trim, cap length. */
export function cleanText(value: unknown, max = 500): string | undefined {
  if (typeof value !== 'string') return undefined;
  const out = value
    .replace(/[\u0000-\u0008\u000b-\u001f\u007f<>]/g, '')
    .replace(/[ \t]+/g, ' ')
    .trim()
    .slice(0, max);
  return out.length > 0 ? out : undefined;
}

export const HHMM = /^([01]\d|2[0-3]):[0-5]\d$/;

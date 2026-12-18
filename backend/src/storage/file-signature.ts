export const UPLOAD_MIME_TYPES = ['application/pdf', 'image/jpeg', 'image/png'] as const;
export type UploadMimeType = (typeof UPLOAD_MIME_TYPES)[number];

/** Claude's per-image limit; PDFs use the configured upload cap. */
export const MAX_IMAGE_BYTES = 5 * 1024 * 1024;

/**
 * Detect the real file type from its first bytes. The client-sent
 * Content-Type and file name are never trusted.
 */
export function detectUploadMime(buf: Buffer): UploadMimeType | null {
  if (buf.length < 8) return null;
  if (buf.subarray(0, 5).toString('latin1') === '%PDF-') return 'application/pdf';
  if (buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) return 'image/jpeg';
  if (buf.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) {
    return 'image/png';
  }
  return null;
}

export const extensionFor = (m: UploadMimeType) =>
  m === 'application/pdf' ? 'pdf' : m === 'image/png' ? 'png' : 'jpg';

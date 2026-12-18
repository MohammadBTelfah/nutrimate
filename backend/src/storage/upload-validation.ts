import { BadRequestException, PayloadTooLargeException, UnsupportedMediaTypeException } from '@nestjs/common';
import { MAX_IMAGE_BYTES, type UploadMimeType, detectUploadMime } from './file-signature.js';

export interface UploadedFileLike {
  buffer: Buffer;
  size: number;
}

/** Real type from magic bytes + size limits (images ≤5 MB for the AI). */
export function validateUpload(file: UploadedFileLike | undefined, maxBytes: number): UploadMimeType {
  if (!file?.buffer?.length) throw new BadRequestException({ code: 'FILE_REQUIRED' });
  const mime = detectUploadMime(file.buffer);
  if (!mime) throw new UnsupportedMediaTypeException({ code: 'UNSUPPORTED_FILE' });
  const limit = mime === 'application/pdf' ? maxBytes : Math.min(maxBytes, MAX_IMAGE_BYTES);
  if (file.size > limit) throw new PayloadTooLargeException({ code: 'FILE_TOO_LARGE', maxBytes: limit });
  return mime;
}

import { detectUploadMime } from './file-signature.js';

describe('detectUploadMime', () => {
  const pad = (b: number[]) => Buffer.concat([Buffer.from(b), Buffer.alloc(16)]);

  it('detects pdf, jpeg and png by magic bytes', () => {
    expect(detectUploadMime(Buffer.from('%PDF-1.7\n%....'))).toBe('application/pdf');
    expect(detectUploadMime(pad([0xff, 0xd8, 0xff, 0xe0]))).toBe('image/jpeg');
    expect(detectUploadMime(pad([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))).toBe('image/png');
  });

  it('rejects other content regardless of claimed type', () => {
    expect(detectUploadMime(Buffer.from('<html><script>alert(1)</script></html>'))).toBeNull();
    expect(detectUploadMime(pad([0x47, 0x49, 0x46, 0x38]))).toBeNull(); // GIF
    expect(detectUploadMime(Buffer.from('%PD'))).toBeNull();
  });
});

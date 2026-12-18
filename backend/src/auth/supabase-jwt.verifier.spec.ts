import { UnauthorizedException } from '@nestjs/common';
import type { ConfigService } from '@nestjs/config';
import { SignJWT, createLocalJWKSet, exportJWK, generateKeyPair, type CryptoKey } from 'jose';
import { SupabaseJwtVerifier } from './supabase-jwt.verifier.js';

const URL_ = 'https://proj.supabase.co';
const ISS = `${URL_}/auth/v1`;

describe('SupabaseJwtVerifier', () => {
  let priv: CryptoKey;
  let otherPriv: CryptoKey;
  let verifier: SupabaseJwtVerifier;

  beforeAll(async () => {
    const kp = await generateKeyPair('ES256');
    priv = kp.privateKey;
    otherPriv = (await generateKeyPair('ES256')).privateKey;
    const jwk = { ...(await exportJWK(kp.publicKey)), kid: 'k1', alg: 'ES256', use: 'sig' };
    const config = { get: () => URL_ } as unknown as ConfigService;
    verifier = new SupabaseJwtVerifier(createLocalJWKSet({ keys: [jwk] }), config as never);
  });

  const sign = (claims: Record<string, unknown>, opts: { key?: CryptoKey; iss?: string; aud?: string; exp?: string } = {}) =>
    new SignJWT({ role: 'authenticated', email: 'a@b.co', ...claims })
      .setProtectedHeader({ alg: 'ES256', kid: 'k1' })
      .setSubject('user-123')
      .setIssuer(opts.iss ?? ISS)
      .setAudience(opts.aud ?? 'authenticated')
      .setIssuedAt()
      .setExpirationTime(opts.exp ?? '1h')
      .sign(opts.key ?? priv);

  it('accepts a valid Supabase token and returns sub as id', async () => {
    await expect(verifier.verify(await sign({}))).resolves.toEqual({ id: 'user-123', email: 'a@b.co' });
  });

  it.each([
    ['wrong signature', () => sign({}, { key: otherPriv })],
    ['wrong issuer', () => sign({}, { iss: 'https://evil.supabase.co/auth/v1' })],
    ['wrong audience', () => sign({}, { aud: 'anon' })],
    ['expired', () => sign({}, { exp: '-1m' })],
    ['anon role', () => sign({ role: 'anon' })],
  ])('rejects %s', async (_, make) => {
    await expect(verifier.verify(await make())).rejects.toBeInstanceOf(UnauthorizedException);
  });

  it('rejects garbage and alg=none tokens', async () => {
    await expect(verifier.verify('not.a.jwt')).rejects.toBeInstanceOf(UnauthorizedException);
    const none = `${Buffer.from('{"alg":"none"}').toString('base64url')}.${Buffer.from(
      JSON.stringify({ sub: 'x', iss: ISS, aud: 'authenticated', role: 'authenticated' }),
    ).toString('base64url')}.`;
    await expect(verifier.verify(none)).rejects.toBeInstanceOf(UnauthorizedException);
  });
});

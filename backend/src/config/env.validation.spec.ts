import { validateEnv } from './env.validation.js';

describe('validateEnv', () => {
  const base = {
    MONGODB_URI: 'mongodb+srv://u:p@cluster.example.net/nutrimate',
    SUPABASE_URL: 'https://abc.supabase.co/',
  };

  it('requires https SUPABASE_URL and strips trailing slash', () => {
    expect(validateEnv(base).SUPABASE_URL).toBe('https://abc.supabase.co');
    expect(() => validateEnv({ ...base, SUPABASE_URL: 'http://abc.supabase.co' })).toThrow(
      /SUPABASE_URL/,
    );
    expect(() => validateEnv({ MONGODB_URI: base.MONGODB_URI })).toThrow(/SUPABASE_URL/);
  });

  it('applies defaults and parses CORS list', () => {
    const env = validateEnv({ ...base, CORS_ORIGINS: 'https://a.com, https://b.com' });
    expect(env.PORT).toBe(3000);
    expect(env.NODE_ENV).toBe('development');
    expect(env.CORS_ORIGINS).toEqual(['https://a.com', 'https://b.com']);
  });

  it('accepts only a sane number of proxy hops', () => {
    expect(validateEnv(base).TRUST_PROXY_HOPS).toBe(3);
    expect(validateEnv({ ...base, TRUST_PROXY_HOPS: '0' }).TRUST_PROXY_HOPS).toBe(0);
    for (const bad of ['-1', '99', 'true']) {
      expect(() => validateEnv({ ...base, TRUST_PROXY_HOPS: bad })).toThrow(/TRUST_PROXY_HOPS/);
    }
  });

  it('rejects a missing MongoDB URI', () => {
    expect(() => validateEnv({})).toThrow(/MONGODB_URI/);
  });

  it('rejects a non-mongodb URI', () => {
    expect(() => validateEnv({ MONGODB_URI: 'postgres://x' })).toThrow(/MONGODB_URI/);
  });

  it('never leaks secret values in the error message', () => {
    try {
      validateEnv({ MONGODB_URI: 'http://user:SuperSecret@host' });
    } catch (e) {
      expect((e as Error).message).not.toContain('SuperSecret');
    }
  });
});

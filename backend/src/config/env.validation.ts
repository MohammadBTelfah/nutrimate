import { z } from 'zod';

// Empty value ("KEY=") counts as unset; surrounding quotes/whitespace are trimmed.
const optionalSecret = z.preprocess(
  (v) => (typeof v === 'string' ? v.trim().replace(/^["']|["']$/g, '') || undefined : v),
  z.string().min(20).optional(),
);

/** Validated at boot; the app refuses to start on invalid configuration. */
export const envSchema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  PORT: z.coerce.number().int().min(1).max(65535).default(3000),
  MONGODB_URI: z
    .string()
    .regex(/^mongodb(\+srv)?:\/\//, 'MONGODB_URI must be a mongodb:// or mongodb+srv:// URI'),
  CORS_ORIGINS: z
    .string()
    .default('')
    .transform((v) =>
      v
        .split(',')
        .map((s) => s.trim())
        .filter(Boolean),
    ),
  THROTTLE_TTL_MS: z.coerce.number().int().positive().default(60_000),
  THROTTLE_LIMIT: z.coerce.number().int().positive().default(100),
  // Proxies between the visitor and this server; the rate limit counts per visitor address.
  // Too low: visitors share one limit. Too high: the address can be forged. Measured on Render: 3.
  TRUST_PROXY_HOPS: z.coerce.number().int().min(0).max(10).default(3),
  // JWT issuer + JWKS source. https only.
  SUPABASE_URL: z
    .url()
    .regex(/^https:\/\//, 'SUPABASE_URL must use https')
    .transform((v) => v.replace(/\/+$/, '')),
  // Server-only secrets. Optional so the API boots without them; the features
  // that need them answer 503 *_NOT_CONFIGURED until they are set.
  SUPABASE_SECRET_KEY: optionalSecret,
  SUPABASE_STORAGE_BUCKET: z
    .string()
    .regex(/^[a-z0-9-]{3,63}$/)
    .default('nutrimate-files'),
  ANTHROPIC_API_KEY: optionalSecret,
  // Highest AI spend per UTC day for all users together. 0 turns the AI features off.
  AI_DAILY_BUDGET_USD: z.coerce.number().min(0).max(1000).default(3),
  PLAN_MAX_UPLOAD_MB: z.coerce.number().int().min(1).max(25).default(10),
});

export type Env = z.infer<typeof envSchema>;

export function validateEnv(raw: Record<string, unknown>): Env {
  const result = envSchema.safeParse(raw);
  if (!result.success) {
    // Report only keys/messages, never values (may contain credentials).
    const issues = result.error.issues
      .map((i) => `${i.path.join('.')}: ${i.message}`)
      .join('; ');
    throw new Error(`Invalid environment configuration: ${issues}`);
  }
  return result.data;
}

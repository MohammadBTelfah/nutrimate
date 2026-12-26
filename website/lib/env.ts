import 'server-only';

/** Only absolute https links are accepted; anything else hides the button. */
function httpsUrl(value: string | undefined): string | undefined {
  if (!value || !URL.canParse(value)) return undefined;
  const url = new URL(value);
  return url.protocol === 'https:' ? url.href : undefined;
}

export const links = () => ({
  apk: httpsUrl(process.env.APK_URL),
  github: httpsUrl(process.env.GITHUB_URL),
});

export function siteUrl(): URL {
  const vercel = process.env.VERCEL_PROJECT_PRODUCTION_URL;
  return new URL(httpsUrl(process.env.SITE_URL) ?? (vercel ? `https://${vercel}` : 'http://localhost:3100'));
}

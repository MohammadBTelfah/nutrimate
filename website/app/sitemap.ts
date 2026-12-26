import type { MetadataRoute } from 'next';
import { siteUrl } from '@/lib/env';

export default function sitemap(): MetadataRoute.Sitemap {
  const url = (path: string) => new URL(path, siteUrl()).href;
  const languages = { ar: url('/'), en: url('/en') };
  return [languages.ar, languages.en].map((u) => ({ url: u, alternates: { languages } }));
}

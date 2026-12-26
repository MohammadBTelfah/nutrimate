import type { MetadataRoute } from 'next';
import { siteUrl } from '@/lib/env';

export default function sitemap(): MetadataRoute.Sitemap {
  const url = (path: string) => new URL(path, siteUrl()).href;
  const pages = [
    { ar: url('/'), en: url('/en') },
    { ar: url('/privacy'), en: url('/en/privacy') },
  ];
  return pages.flatMap((languages) => [languages.ar, languages.en].map((u) => ({ url: u, alternates: { languages } })));
}

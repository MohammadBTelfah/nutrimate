import type { Metadata, Viewport } from 'next';
import { headers } from 'next/headers';
import type { ReactNode } from 'react';
import type { Content } from './content';
import { siteUrl } from './env';
import { fontVars } from './fonts';
import '@/app/globals.css';

export const viewport: Viewport = { themeColor: '#14402F' };

export async function Document({ t, children }: { t: Content; children: ReactNode }) {
  // Reading the request makes the page dynamic, so Next can put the CSP nonce on its scripts.
  await headers();
  return (
    <html lang={t.lang} dir={t.dir} className={fontVars}>
      <body>{children}</body>
    </html>
  );
}

export function pageMetadata(t: Content): Metadata {
  const path = t.lang === 'ar' ? '/' : '/en';
  const image = { url: `/og-${t.lang}.png`, width: 1200, height: 630, alt: t.meta.ogAlt };
  return {
    metadataBase: siteUrl(),
    title: t.meta.title,
    description: t.meta.description,
    alternates: { canonical: path, languages: { ar: '/', en: '/en', 'x-default': '/' } },
    openGraph: {
      type: 'website', url: path, siteName: t.brand, title: t.meta.title, description: t.meta.description,
      locale: t.lang === 'ar' ? 'ar_JO' : 'en_US', images: [image],
    },
    twitter: { card: 'summary_large_image', title: t.meta.title, description: t.meta.description, images: [image] },
  };
}

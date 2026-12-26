import type { Metadata } from 'next';
import { ar, en } from '@/lib/content';
import { Document } from '@/lib/document';

export const metadata: Metadata = { title: '404 | NutriMate', robots: { index: false } };

export default function NotFound() {
  return (
    <Document t={ar}>
      <main className="wrap grid min-h-svh content-center gap-14 py-16">
        {[ar, en].map((t) => (
          <div key={t.lang} lang={t.lang} dir={t.dir}>
            {t.lang === 'ar' ? <h1>{t.notFound.title}</h1> : <h2>{t.notFound.title}</h2>}
            <p className="mt-3">{t.notFound.text}</p>
            <a className="text-link mt-3 inline-block" href={t.lang === 'ar' ? '/' : '/en'}>{t.notFound.home}</a>
          </div>
        ))}
      </main>
    </Document>
  );
}

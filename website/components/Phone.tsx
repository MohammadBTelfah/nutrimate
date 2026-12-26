import type { Lang } from '@/lib/content';

type Props = { screen: 'review' | 'today' | 'week'; lang: Lang; alt: string; className?: string };

/** A real app screen, rendered from the app's own code with demo data. */
export function Phone({ screen, lang, alt, className = '' }: Props) {
  return (
    <div className={`phone ${className}`}>
      {/* eslint-disable-next-line @next/next/no-img-element -- already sized webp; no image service needed */}
      <img src={`/screens/${screen}-${lang}.webp`} width={600} height={1299} alt={alt} loading="lazy" decoding="async" />
    </div>
  );
}

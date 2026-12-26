import type { Content } from '@/lib/content';
import { contactEmail, privacy, privacyPath } from '@/lib/privacy';
import { Mark } from './Mark';

export function Policy({ t }: { t: Content }) {
  const p = privacy[t.lang];
  const home = t.lang === 'ar' ? '/' : '/en';
  return (
    <>
      <a className="skip" href="#main">{t.skip}</a>

      <header className="freezer enamel">
        <a className="badge" href={home}>
          <Mark className="badge-mark" />
          <span lang="en" dir="ltr">NutriMate</span>
        </a>
        <nav aria-label={t.nav.label}>
          <a href={privacyPath(t.other.lang)} hrefLang={t.other.lang} lang={t.other.lang}>{t.other.label}</a>
        </nav>
      </header>

      <main id="main" tabIndex={-1} className="policy">
        <article className="wrap">
          <h1>{p.title}</h1>
          <p className="policy-date">{p.updated}</p>
          {p.intro.map((text) => <p key={text}>{text}</p>)}
          {p.sections.map((s) => (
            <section key={s.id} id={s.id} aria-labelledby={`${s.id}-title`}>
              <h2 id={`${s.id}-title`}>{s.title}</h2>
              {s.body.map((part) =>
                typeof part === 'string'
                  ? <p key={part}>{part}</p>
                  : <ul key={part[0]}>{part.map((item) => <li key={item}>{item}</li>)}</ul>,
              )}
            </section>
          ))}
          <p className="policy-contact">
            {p.contact} <a href={`mailto:${contactEmail}`} dir="ltr">{contactEmail}</a>
          </p>
        </article>
      </main>

      <footer className="footer enamel">
        <div className="wrap"><a className="text-link" href={home}>{p.home}</a></div>
      </footer>
    </>
  );
}

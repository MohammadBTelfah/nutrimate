import type { Content } from '@/lib/content';
import { links } from '@/lib/env';
import { privacy, privacyPath } from '@/lib/privacy';
import { Food } from './Food';
import { Mark } from './Mark';
import { Motion } from './Motion';
import { Phone } from './Phone';

function Sheet({ t }: { t: Content['sheet'] }) {
  return (
    <div className="sheet">
      <span className="magnet"><Mark /></span>
      <p className="sheet-title">{t.title}</p>
      <ul>
        {t.rows.map((r) => (
          <li key={r.meal}>
            <span className="sheet-meal">{r.meal}</span>
            <span className="sheet-time">{r.time}</span>
            <span className="sheet-foods">{r.foods}</span>
            <span className="strip" aria-hidden="true">{r.meal}</span>
          </li>
        ))}
      </ul>
    </div>
  );
}

export function Page({ t }: { t: Content }) {
  const { apk, github } = links();
  const apkButton = apk && <a className="cta" href={apk}>{t.download.apk}</a>;

  return (
    <>
      <a className="skip" href="#main">{t.skip}</a>

      <header className="freezer enamel">
        <a className="badge" href={t.lang === 'ar' ? '/' : '/en'}>
          <Mark className="badge-mark" />
          <span lang="en" dir="ltr">NutriMate</span>
        </a>
        <nav aria-label={t.nav.label}>
          <a className="wide" href="#how">{t.nav.how}</a>
          <a className="wide" href="#week">{t.nav.week}</a>
          <a className="wide" href="#download">{t.nav.download}</a>
          <a href={t.other.href} hrefLang={t.other.lang} lang={t.other.lang}>{t.other.label}</a>
        </nav>
      </header>

      <main id="main" tabIndex={-1}>
        <section className="hero enamel">
          <span className="handle" aria-hidden="true" />
          <div className="wrap hero-grid">
            <div>
              <h1>
                <span>{t.hero.title[0]}</span> <span>{t.hero.title[1]}</span>
              </h1>
              <p className="lead">{t.hero.text}</p>
              <div className="actions">
                {apkButton}
                <a className="text-link" href="#how">{t.hero.more}</a>
              </div>
            </div>
            <div className="hero-sheet"><Sheet t={t.sheet} /></div>
          </div>
        </section>

        <section id="how" className="how enamel" aria-labelledby="how-title">
          <div className="wrap how-grid">
            <div>
              <h2 id="how-title">{t.how.title}</h2>
              <ol className="steps">
                {t.how.steps.map((s) => (
                  <li key={s.title}>
                    <h3>{s.title}</h3>
                    <p>{s.text}</p>
                  </li>
                ))}
              </ol>
            </div>
            <div className="how-stage">
              <div className="how-sheet" aria-hidden="true"><Sheet t={t.sheet} /></div>
              <Phone screen="review" lang={t.lang} alt={t.how.reviewAlt} className="phone-review" />
              <Phone screen="today" lang={t.lang} alt={t.how.todayAlt} className="phone-today" />
            </div>
          </div>
        </section>

        <section id="week" className="week" aria-labelledby="week-title">
          <div className="week-stage">
            <div className="wrap week-grid">
              <div className="week-copy">
                <h2 id="week-title">{t.week.title}</h2>
                <p>{t.week.text}</p>
                <p className="note">{t.week.note}</p>
                <Phone screen="week" lang={t.lang} alt={t.week.alt} className="phone-week" />
              </div>
              <ol className="shelves" aria-label={t.week.shelves}>
                {t.week.days.map((dishes, i) => (
                  <li key={i} className="shelf">
                    <span className="shelf-day">{t.week.day} {i + 1}</span>
                    <ul>
                      {dishes.map(([food, name]) => (
                        <li key={name} className="dish">
                          <Food name={food} />
                          <span className="dish-name">{name}</span>
                        </li>
                      ))}
                    </ul>
                  </li>
                ))}
              </ol>
            </div>
            {/* The door only exists for the scroll story, so its words repeat what the page already says. */}
            <div className="door enamel" aria-hidden="true">
              <span className="handle" />
              <div className="door-face door-ask"><p className="door-question">{t.week.title}</p></div>
              <div className="door-face door-paper"><Sheet t={t.sheet} /></div>
            </div>
          </div>
        </section>

        <section id="download" className="download enamel" aria-labelledby="download-title">
          <span className="handle" aria-hidden="true" />
          <div className="wrap download-grid">
            <div>
            <span className="magnet magnet-big" aria-hidden="true"><Mark /></span>
            <h2 id="download-title">
              <span>{t.download.title[0]}</span> <span>{t.download.title[1]}</span>
            </h2>
            <p className="lead">{t.download.text}</p>
            {(apk || github) && (
              <div className="actions">
                {apkButton}
                {github && <a className="text-link" href={github}>{t.download.github}</a>}
              </div>
            )}
            {apk && <p className="hint">{t.download.hint}</p>}
            </div>
            <Phone screen="today" lang={t.lang} alt="" className="phone-last" />
          </div>
        </section>
      </main>

      <footer className="footer enamel">
        <div className="wrap footer-row">
          <p>{t.download.disclaimer}</p>
          <a className="text-link" href={privacyPath(t.lang)}>{privacy[t.lang].title}</a>
        </div>
      </footer>
      <Motion />
    </>
  );
}

import gsap from 'gsap';
import { ScrollTrigger } from 'gsap/ScrollTrigger';
import Lenis from 'lenis';

gsap.registerPlugin(ScrollTrigger);

const $ = (s: string) => document.querySelector<HTMLElement>(s)!;
const $$ = (s: string) => gsap.utils.toArray<HTMLElement>(s);

/** Builds every scroll animation (transform and opacity only). Returns a function that removes all of it. */
export function startStory(): () => void {
  const mm = gsap.matchMedia();

  mm.add(
    { motion: '(prefers-reduced-motion: no-preference)', wide: '(min-width: 1024px) and (min-height: 640px)' },
    (ctx) => {
      const { motion, wide } = ctx.conditions as { motion: boolean; wide: boolean };
      if (!motion) return;
      const root = document.documentElement;
      root.classList.add('motion');
      // Toward the end side: left in Arabic, right in English.
      const end = root.dir === 'rtl' ? -1 : 1;

      const lenis = new Lenis({ autoRaf: false, anchors: true });
      const raf = (time: number) => lenis.raf(time * 1000);
      lenis.on('scroll', ScrollTrigger.update);
      // Pinning makes the page longer: without this Lenis stops at the old end of the page.
      const measure = () => lenis.resize();
      ScrollTrigger.addEventListener('refresh', measure);
      gsap.ticker.add(raf);
      gsap.ticker.lagSmoothing(0);

      // 1. The paper stays on the fridge while the reader leaves.
      gsap.to('.hero-sheet', {
        y: 90,
        ease: 'none',
        scrollTrigger: { trigger: '.hero', start: 'top top', end: 'bottom top', scrub: true },
      });

      // 2. The rows slide from the paper into the phone.
      const review = $('.phone-review');
      const strips = $$('.how-sheet .strip');
      const intoPhone = (axis: 'x' | 'y') => (_: number, el: HTMLElement) => {
        const from = el.getBoundingClientRect();
        const to = review.getBoundingClientRect();
        // The phone is moved while the timeline waits: use its resting place.
        const moved = Number(gsap.getProperty(review, axis));
        return axis === 'x'
          ? to.left - moved + to.width / 2 - (from.left + from.width / 2)
          : to.top - moved + to.height * 0.4 - (from.top + from.height / 2);
      };
      const how = gsap.timeline({
        defaults: { ease: 'power2.out' },
        scrollTrigger: wide
          ? { trigger: '.how', start: 'top top', end: '+=170%', pin: true, scrub: 0.6, invalidateOnRefresh: true }
          : { trigger: '.how-stage', start: 'top 75%', end: 'bottom 85%', scrub: 0.6, invalidateOnRefresh: true },
      });
      how
        .from(review, { y: () => innerHeight * 0.7, duration: 1 }, 0.3)
        .set(strips, { opacity: 1 }, 1.3)
        .to(strips, { x: intoPhone('x'), y: intoPhone('y'), scale: 0.5, duration: 0.9, stagger: 0.18, ease: 'power1.in' }, 1.3)
        .to(strips, { opacity: 0, duration: 0.15, stagger: 0.18 }, 2.1)
        .from('.phone-today', { y: () => innerHeight * 0.8, duration: 1 }, 3)
        .to({}, { duration: 0.6 });

      // 3. The door opens, the empty shelves fill day by day, and the door closes again.
      const door = $('.door');
      const open = { rotationY: end * -112, transformPerspective: () => innerWidth * 2.6 };
      const week = gsap.timeline({
        defaults: { ease: 'none' },
        scrollTrigger: { trigger: '.week', start: 'top top', end: '+=330%', pin: '.week-stage', scrub: 0.6, invalidateOnRefresh: true },
      });
      week
        .fromTo(door, { rotationY: 0, transformPerspective: open.transformPerspective }, { ...open, duration: 2, ease: 'power1.inOut' })
        .set(door, { autoAlpha: 0 })
        .set('.door-ask', { opacity: 0 })
        // It closes with the paper back on it, for "leave the paper on the fridge".
        .set('.door-paper', { opacity: 1 });
      $$('.shelf').forEach((shelf, i) => {
        week.from(shelf.querySelectorAll('.dish'), { y: -26, opacity: 0, duration: 0.4, stagger: 0.1, ease: 'power2.in' }, 2 + i * 0.45);
      });
      // On short screens the fridge is taller than the view: move down the shelves while they fill.
      week.to('.week-grid', { y: () => Math.min(0, innerHeight - $('.week-grid').offsetHeight), duration: 7 * 0.45 }, 2.3);
      week.to({}, { duration: 1 }).set(door, { autoAlpha: 1 }).to(door, { rotationY: 0, duration: 1.6, ease: 'power1.in' });

      // 4. The magnet snaps onto the closed door.
      gsap.from('.magnet-big', {
        y: -60, scale: 1.5, opacity: 0, duration: 0.5, ease: 'power3.in',
        scrollTrigger: { trigger: '.download', start: 'top 45%', toggleActions: 'play none none reverse' },
      });

      ScrollTrigger.refresh();
      // Pinning made the page longer: keep a #link opened directly on its section.
      if (location.hash.length > 1) {
        const target = document.getElementById(location.hash.slice(1));
        if (target) lenis.scrollTo(target, { immediate: true });
      }

      return () => {
        ScrollTrigger.removeEventListener('refresh', measure);
        gsap.ticker.remove(raf);
        lenis.destroy();
        root.classList.remove('motion');
        gsap.set('.door, .phone, .strip, .dish, .hero-sheet, .week-grid, .magnet-big', { clearProps: 'all' });
      };
    },
  );

  // Late fonts can change heights.
  void document.fonts.ready.then(() => ScrollTrigger.refresh());

  return () => mm.revert();
}

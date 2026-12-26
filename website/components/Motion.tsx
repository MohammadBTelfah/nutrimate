'use client';

import { useEffect } from 'react';

/** Loads the scroll story after the page is usable. Without it the page is complete and still. */
export function Motion() {
  useEffect(() => {
    if (matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    let stop: (() => void) | undefined;
    let gone = false;
    const load = () =>
      import('@/lib/story').then(({ startStory }) => {
        if (!gone) stop = startStory();
      });
    const idle = 'requestIdleCallback' in window;
    const id = idle ? requestIdleCallback(load, { timeout: 1200 }) : window.setTimeout(load, 300);
    return () => {
      gone = true;
      if (idle) cancelIdleCallback(id);
      else clearTimeout(id);
      stop?.();
    };
  }, []);
  return null;
}

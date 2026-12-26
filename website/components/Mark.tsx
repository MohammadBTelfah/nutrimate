/** The NutriMate leaf-fork from the app icon, without its dot. */
export function Mark({ className }: { className?: string }) {
  return (
    <svg viewBox="0.08 0.12 0.8 0.8" className={className} aria-hidden="true" focusable="false">
      <path d="M0.20 0.80 C0.14 0.42 0.40 0.16 0.82 0.18 C0.84 0.60 0.58 0.86 0.20 0.80 Z" fill="currentColor" />
      <g className="mark-veins" strokeLinecap="round" fill="none">
        <path d="M0.13 0.87 L0.72 0.28" strokeWidth="0.045" />
        <path d="M0.39 0.61 L0.5088 0.6268 M0.39 0.61 L0.3732 0.4912 M0.53 0.47 L0.62405 0.4833 M0.53 0.47 L0.5167 0.37595" strokeWidth="0.028" />
      </g>
    </svg>
  );
}

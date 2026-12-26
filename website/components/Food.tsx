/** Flat food drawings, all standing on the same shelf line (y = 60). */
const art = {
  labneh: (
    <>
      <ellipse cx="40" cy="38" rx="31" ry="9" fill="#FFFDF6" />
      <path d="M20 38c6-7 14 3 20-2s13-3 19 1c-4 5-34 7-39 1Z" fill="#B9B04A" />
      <path d="M9 38a31 9 0 0 0 62 0c0 13-12 22-23 22H32C21 60 9 51 9 38Z" fill="#2F6E8E" />
      <path d="M15 47a31 9 0 0 0 50 0l-3 5a31 9 0 0 1-44 0Z" fill="#E6EEF0" />
    </>
  ),
  chicken: (
    <>
      <ellipse cx="40" cy="55" rx="37" ry="5" fill="#C9BFA6" />
      <path d="M18 51c-3-15 8-26 23-25 12 1 17 9 19 14l9-5c4-2 7 3 4 6 3 2 0 7-4 5l-9 1c-3 4-8 6-15 6H26c-4 0-7-1-8-2Z" fill="#A8672B" />
      <path d="M27 43c1-7 7-11 14-11" stroke="#D99A55" strokeWidth="3" strokeLinecap="round" fill="none" />
    </>
  ),
  soup: (
    <>
      <ellipse cx="40" cy="35" rx="28" ry="8" fill="#D8952B" />
      <path d="M30 35c4-3 7 2 11 0s6-2 9 0" stroke="#F2C66B" strokeWidth="2.5" strokeLinecap="round" fill="none" />
      <path d="M12 35a28 8 0 0 0 56 0c0 12-6 21-14 24l-2 1H28l-2-1c-8-3-14-12-14-24Z" fill="#7A3B2A" />
    </>
  ),
  eggs: (
    <>
      <path d="M31 60c-9 0-15-6-15-15 0-10 7-22 15-22s15 12 15 22c0 9-6 15-15 15Z" fill="#E3BE93" />
      <path d="M54 60c-7 0-13-5-13-13 0-9 6-19 13-19s13 10 13 19c0 8-6 13-13 13Z" fill="#F1D9B8" />
    </>
  ),
  rice: (
    <>
      <path d="M12 42c3-14 16-20 28-20s25 6 28 20Z" fill="#B98A4E" />
      <path d="M24 32l5 3m6-8 5 2m7 1 5 3m-20 3 5 2m10-1 5 2" stroke="#6D4522" strokeWidth="2.5" strokeLinecap="round" />
      <path d="M8 42h64c0 9-8 18-18 18H26C16 60 8 51 8 42Z" fill="#FFFDF6" />
      <path d="M11 48h58l-2 4H13Z" fill="#7FA05A" />
    </>
  ),
  yogurt: (
    <>
      <path d="M24 20h32l-4 40H28Z" fill="#FFFDF6" />
      <path d="M21 15h38v6H21Z" fill="#2F6E8E" />
      <path d="M25.5 33h29l-1.5 14h-26Z" fill="#9CC3D3" />
    </>
  ),
  bread: (
    <>
      <ellipse cx="40" cy="52" rx="35" ry="8" fill="#B07B41" />
      <ellipse cx="40" cy="47" rx="35" ry="8" fill="#D6A568" />
      <ellipse cx="40" cy="42" rx="35" ry="8" fill="#E6BF87" />
      <path d="M22 41c4-3 9-3 13-1m9 3c5-3 10-3 14-1" stroke="#A56F36" strokeWidth="2.5" strokeLinecap="round" fill="none" />
    </>
  ),
  fish: (
    <>
      <ellipse cx="40" cy="56" rx="37" ry="4" fill="#C9BFA6" />
      <path d="M8 41c10-14 32-17 47-4l14-9c2 9 2 17 0 26l-14-9C40 58 18 55 8 41Z" fill="#6F8B98" />
      <path d="M8 41c14 6 31 7 47 4C40 58 18 55 8 41Z" fill="#B9CAD0" />
      <circle cx="19" cy="38" r="2.5" fill="#1B2A2F" />
    </>
  ),
  salad: (
    <>
      <path d="M12 40c-3-9 6-15 12-11 2-9 14-11 18-3 8-6 18 0 16 8 7 0 10 4 9 8Z" fill="#5C8A3A" />
      <circle cx="30" cy="35" r="6" fill="#B8382B" />
      <circle cx="51" cy="36" r="5" fill="#B8382B" />
      <path d="M8 40h64c0 10-9 20-19 20H27C17 60 8 50 8 40Z" fill="#E9E2CC" />
      <path d="M8 40h64l-1 5H9Z" fill="#CFC4A3" />
    </>
  ),
  oats: (
    <>
      <path d="M14 24h22v30a6 6 0 0 1-6 6H20a6 6 0 0 1-6-6Z" fill="#D9BC86" />
      <path d="M12 17h26v7H12Z" fill="#8C5A2B" />
      <path d="M45 30l5-9v-7h12v7l5 9v26a4 4 0 0 1-4 4H49a4 4 0 0 1-4-4Z" fill="#FFFDF6" />
      <path d="M45 38h22v11H45Z" fill="#9CC3D3" />
    </>
  ),
  stew: (
    <>
      <path d="M36 17h8v6h-8ZM14 23h52v6H14Z" fill="#1E5A43" />
      <path d="M12 31h56v21a8 8 0 0 1-8 8H20a8 8 0 0 1-8-8Z" fill="#2F7A5C" />
      <path d="M4 36h8v7H4Zm64 0h8v7h-8Z" fill="#1E5A43" />
    </>
  ),
  apple: (
    <>
      <path d="M40 30c-9-7-24-2-23 13 1 10 8 17 15 17 4 0 5-1 8-1s4 1 8 1c7 0 14-7 15-17 1-15-14-20-23-13Z" fill="#8FAE4B" />
      <path d="M40 31c0-6 1-10 4-14" stroke="#6D4522" strokeWidth="3" strokeLinecap="round" fill="none" />
      <path d="M45 21c3-6 10-7 14-5-2 6-9 8-14 5Z" fill="#3F7A3A" />
    </>
  ),
};

export type FoodName = keyof typeof art;

export function Food({ name }: { name: FoodName }) {
  return (
    <svg viewBox="0 0 80 60" className="food" aria-hidden="true" focusable="false">
      {art[name]}
    </svg>
  );
}

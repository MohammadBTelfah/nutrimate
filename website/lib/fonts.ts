import { Lalezar, Readex_Pro } from 'next/font/google';

export const lalezar = Lalezar({ weight: '400', subsets: ['arabic', 'latin'], variable: '--font-lalezar', display: 'swap' });
export const readex = Readex_Pro({ subsets: ['arabic', 'latin'], variable: '--font-readex', display: 'swap' });
export const fontVars = `${lalezar.variable} ${readex.variable}`;

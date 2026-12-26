import type { ReactNode } from 'react';
import { en } from '@/lib/content';
import { Document, pageMetadata } from '@/lib/document';

export { viewport } from '@/lib/document';
export const generateMetadata = () => pageMetadata(en);

export default function Layout({ children }: { children: ReactNode }) {
  return <Document t={en}>{children}</Document>;
}

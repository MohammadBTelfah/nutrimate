import type { ReactNode } from 'react';
import { ar } from '@/lib/content';
import { Document, pageMetadata } from '@/lib/document';

export { viewport } from '@/lib/document';
export const generateMetadata = () => pageMetadata(ar);

export default function Layout({ children }: { children: ReactNode }) {
  return <Document t={ar}>{children}</Document>;
}

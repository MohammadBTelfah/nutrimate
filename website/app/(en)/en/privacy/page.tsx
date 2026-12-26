import { Policy } from '@/components/Policy';
import { en } from '@/lib/content';
import { policyMetadata } from '@/lib/document';

export const generateMetadata = () => policyMetadata(en);

export default function Privacy() {
  return <Policy t={en} />;
}

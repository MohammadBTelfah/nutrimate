import { Policy } from '@/components/Policy';
import { ar } from '@/lib/content';
import { policyMetadata } from '@/lib/document';

export const generateMetadata = () => policyMetadata(ar);

export default function Privacy() {
  return <Policy t={ar} />;
}

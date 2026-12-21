import type { Metadata } from 'next';
import type { ReactElement } from 'react';
import { EducationHubExperience } from '../../components/learn/EducationHubExperience';

export const metadata: Metadata = {
  title: 'Learn',
  description:
    'Plain-language guides to self-custody, recovery phrases, network fees, token standards, Bitcoin and Ethereum.',
  robots: { index: false, follow: false },
  alternates: { canonical: 'https://auvorawallet.com/learn' },
};

export default function LearnPage(): ReactElement {
  return <EducationHubExperience />;
}

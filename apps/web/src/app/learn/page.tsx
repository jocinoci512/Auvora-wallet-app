import { publicMetadata } from '../../lib/public-metadata';
import type { ReactElement } from 'react';
import { EducationHubExperience } from '../../components/learn/EducationHubExperience';

export const metadata = publicMetadata(
  'Learn',
  'Plain-language guides to self-custody, recovery phrases, network fees, token standards, Bitcoin and Ethereum.',
  'https://auvorawallet.com/learn',
);

export default function LearnPage(): ReactElement {
  return <EducationHubExperience />;
}

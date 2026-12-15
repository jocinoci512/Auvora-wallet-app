import type { ReactElement } from 'react';
import { TransactionDetailExperience } from '../../../components/activity/TransactionDetailExperience';

export default async function TransactionDetailPage({
  params,
}: {
  params: Promise<{ txId: string }>;
}): Promise<ReactElement> {
  const { txId } = await params;
  return <TransactionDetailExperience txId={txId} />;
}

import { redirect } from 'next/navigation';

export default function WalletSafetyPage(): never {
  redirect('/learn/recovery-phrase');
}

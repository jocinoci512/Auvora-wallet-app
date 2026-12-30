import type { ReactElement } from 'react';
import { LockedAction } from '../../../components/transaction/LockedAction';

export default function SignPage(): ReactElement {
  return <LockedAction action="Sign" />;
}

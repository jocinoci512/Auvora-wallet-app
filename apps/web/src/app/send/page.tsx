import type { ReactElement } from 'react';
import { LockedAction } from '../../components/transaction/LockedAction';

export default function SendPage(): ReactElement {
  return <LockedAction action="Send" />;
}

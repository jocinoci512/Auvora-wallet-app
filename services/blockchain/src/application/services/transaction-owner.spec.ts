import { NotFoundError } from '../../domain';
import { TransactionEngine } from './transaction-engine.service';

function engine(findByIdOrHashForOwner: jest.Mock): TransactionEngine {
  return new TransactionEngine(
    {} as never,
    { findByIdOrHashForOwner } as never,
    {} as never,
    {} as never,
    {} as never,
    {} as never,
    {} as never,
    {} as never,
  );
}

describe('getTransactionForOwner', () => {
  it('does not return a transaction that belongs to another account', async () => {
    const findByIdOrHashForOwner = jest.fn().mockResolvedValue(null);
    await expect(
      engine(findByIdOrHashForOwner).getTransactionForOwner('tx-1', 'user-b'),
    ).rejects.toBeInstanceOf(NotFoundError);
    expect(findByIdOrHashForOwner).toHaveBeenCalledWith('tx-1', 'user-b');
  });

  it('returns the record only after the repository confirms the caller owns it', async () => {
    const record = { id: 'tx-1' };
    const findByIdOrHashForOwner = jest.fn().mockResolvedValue(record);
    await expect(
      engine(findByIdOrHashForOwner).getTransactionForOwner('tx-1', 'user-a'),
    ).resolves.toBe(record);
    expect(findByIdOrHashForOwner).toHaveBeenCalledWith('tx-1', 'user-a');
  });
});

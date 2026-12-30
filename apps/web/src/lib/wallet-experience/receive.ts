import { NETWORKS, TOKENS } from './types';

export const receiveNetworks = NETWORKS.filter((network) => network.id !== 'solana');

export function receiveSelection(asset: string | null) {
  const symbol = asset?.toUpperCase();
  const token = TOKENS.find((item) => item.id === (symbol === 'POL' ? 'MATIC' : symbol));
  const network = token?.networks.find((id) => receiveNetworks.some((entry) => entry.id === id));
  return token && network
    ? { network, asset: token.id }
    : ({ network: 'ethereum', asset: 'ETH' } as const);
}

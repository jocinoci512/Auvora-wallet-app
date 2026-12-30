'use client';

import Link from 'next/link';
import { useSearchParams } from 'next/navigation';
import { useMemo, useState, type ReactElement } from 'react';
import { TOKENS, type WalletAsset, type WalletNetwork } from '../../lib/wallet-experience/types';
import { ReleaseConfig } from '../../lib/release/config';
import { TransactionShell } from '../transaction/TransactionShell';
import { networkLabel, resolveNetwork } from '../../lib/product/networks';
import '../../app/core-experience.css';
import '../../app/wallet-flow.css';

import { receiveNetworks, receiveSelection } from '../../lib/wallet-experience/receive';

const ADDRESS_FORMAT: Record<WalletNetwork, string> = {
  bitcoin: 'Bitcoin bech32 or legacy (bc1… / 1… / 3…)',
  ethereum: 'EVM 0x address (42 characters)',
  solana: 'Solana base58 address',
  polygon: 'EVM 0x address (same format as Ethereum, Polygon network)',
  bnb: 'EVM 0x address (same format as Ethereum, BNB Smart Chain)',
  tron: 'Tron address starting with T',
};

export function ReceiveExperience(): ReactElement {
  const searchParams = useSearchParams();
  const initial = receiveSelection(searchParams.get('asset'));
  const [network, setNetwork] = useState<WalletNetwork>(initial.network);
  const [asset, setAsset] = useState<WalletAsset>(initial.asset);
  const tokens = useMemo(() => TOKENS.filter((t) => t.networks.includes(network)), [network]);
  const net = resolveNetwork(network);
  const networkName = net?.label ?? networkLabel(network);

  return (
    <TransactionShell
      className="wf"
      title="Receive"
      subtitle="Explore network formats. Deposits are disabled."
      reassure="Assets sent on the wrong network may be unrecoverable."
      backHref="/dashboard"
    >
      <section className="cx-panel">
        <p className="wf-kicker">Selected network</p>
        <div className="wf-idrow" style={{ marginBottom: '1rem' }}>
          <span className="wf-netmark" aria-hidden>
            {net?.mark ?? networkName.slice(0, 1)}
          </span>
          <span>
            <strong>{networkName}</strong>
            <small>{ADDRESS_FORMAT[network]}</small>
          </span>
        </div>
        <h2>Asset and network</h2>
        <div className="cx-choice-grid" role="group" aria-label="Network">
          {receiveNetworks.map((n) => (
            <button
              key={n.id}
              type="button"
              className={`cx-choice ${network === n.id ? 'cx-choice--on' : ''}`}
              aria-pressed={network === n.id}
              onClick={() => {
                setNetwork(n.id);
                const first = TOKENS.find((t) => t.networks.includes(n.id));
                if (first) setAsset(first.id);
              }}
            >
              <strong>{n.label}</strong>
              <span>{n.asset === 'MATIC' ? 'POL' : n.asset}</span>
            </button>
          ))}
        </div>
        <label className="cx-field">
          <span>Token</span>
          <select value={asset} onChange={(e) => setAsset(e.target.value as WalletAsset)}>
            {tokens.map((t) => (
              <option key={t.id} value={t.id}>
                {t.id === 'MATIC' ? 'Polygon (POL)' : t.label + ' (' + t.id + ')'}
              </option>
            ))}
          </select>
        </label>
      </section>

      <section className="cx-panel" aria-label="Deposit availability">
        <div className="cx-alert cx-alert--warn" role="status">
          {ReleaseConfig.fundingBlockedMessage}
        </div>
        <p>
          {asset === 'MATIC' ? 'POL' : asset} · {networkName}
        </p>
        <p>
          Address formats can be identical across networks. Always check both the asset and network.
        </p>
        <div className="cx-success__cta">
          <Link href="/dashboard" className="cx-btn cx-btn--primary">
            Back to wallet
          </Link>
        </div>
      </section>
    </TransactionShell>
  );
}

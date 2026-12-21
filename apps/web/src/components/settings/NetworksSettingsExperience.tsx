'use client';

import { Alert } from '@auvora/ui';
import { useEffect, useState, type ReactElement } from 'react';
import { OFFERED_NETWORKS } from '../../lib/product/networks';
import { getAccountPrefs, setAccountPrefs } from '../../lib/settings/prefs';
import { useTimedToast } from '../../lib/settings/use-timed-toast';
import { PlatformShell } from '../platform/PlatformShell';
import { SettingsSectionNav } from './SettingsSectionNav';
import { FeedbackToast } from '../status/FeedbackToast';

export function NetworksSettingsExperience(): ReactElement {
  const [network, setNetwork] = useState('ethereum');
  const { toast, tone, showToast } = useTimedToast(1600);

  useEffect(() => {
    const stored = getAccountPrefs().defaultNetwork.toLowerCase();
    const match = OFFERED_NETWORKS.find(
      (n) => n.id === stored || n.symbol.toLowerCase() === stored,
    );
    setNetwork(match?.id ?? 'ethereum');
  }, []);

  return (
    <PlatformShell
      title="Networks"
      subtitle="Bitcoin, Ethereum, BNB Smart Chain, Polygon, and Tron. Solana is not available in this release."
      reassure="Choosing a default only affects new actions in this browser. It does not create a signing key."
      backHref="/settings"
      backLabel="Settings"
      nav={<SettingsSectionNav current="/settings/networks" />}
    >
      {toast ? <FeedbackToast message={toast} tone={tone} /> : null}

      <section className="cx-panel">
        <h2>Supported networks</h2>
        <ul className="network-choices">
          {OFFERED_NETWORKS.map((n) => (
            <li key={n.id}>
              <label
                className="network-choice"
                style={{
                  display: 'grid',
                  gridTemplateColumns: '1.25rem minmax(0, 1fr) auto',
                  alignItems: 'center',
                  gap: '0.85rem',
                }}
              >
                <input
                  type="radio"
                  name="default-network"
                  checked={network === n.id}
                  onChange={() => {
                    setNetwork(n.id);
                    setAccountPrefs({ defaultNetwork: n.id.toUpperCase() });
                    showToast(`Default network · ${n.label}`, { tone: 'success' });
                  }}
                  aria-label={`Use ${n.label}`}
                />
                <span className="network-choice__name">{n.label}</span>
                <span className="network-choice__symbol">{n.symbol}</span>
              </label>
            </li>
          ))}
        </ul>
        <Alert tone="info" title="No custom networks">
          Additional chains and custom RPC URLs are not enabled in this release.
        </Alert>
      </section>
    </PlatformShell>
  );
}

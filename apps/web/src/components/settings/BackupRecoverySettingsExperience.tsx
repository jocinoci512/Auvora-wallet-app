'use client';

import { StatusBadge, Switch } from '@auvora/ui';
import Link from 'next/link';
import { useEffect, useState, type ReactElement } from 'react';
import { getSecurityPrefs, setSecurityPrefs } from '../../lib/wallet-experience/security-prefs';
import { getBackupPrefs, setBackupPrefs, type BackupPrefs } from '../../lib/settings/prefs';
import { useTimedToast } from '../../lib/settings/use-timed-toast';
import { PlatformShell } from '../platform/PlatformShell';
import { SettingsSectionNav } from './SettingsSectionNav';

export function BackupRecoverySettingsExperience(): ReactElement {
  const { toast, showToast } = useTimedToast(1600);

  const [reminderOn, setReminderOn] = useState(true);

  useEffect(() => {
    const b = getBackupPrefs();
    setReminderOn(b.reminderEnabled || getSecurityPrefs().backupReminderEnabled);
  }, []);

  function patch(next: Partial<BackupPrefs>): void {
    setBackupPrefs(next);
    if (typeof next.reminderEnabled === 'boolean') {
      setReminderOn(next.reminderEnabled);
      setSecurityPrefs({ backupReminderEnabled: next.reminderEnabled });
    }
    showToast('Backup preference saved');
  }

  return (
    <PlatformShell
      title="Backup & recovery"
      subtitle="Practice with sample words only."
      reassure="Never enter a real recovery phrase in a browser."
      backHref="/settings"
      backLabel="Settings"
      nav={<SettingsSectionNav current="/settings/backup" />}
      actions={
        <Link href="/wallets/recovery" className="cx-btn cx-btn--primary">
          Practice recovery
        </Link>
      }
    >
      {toast ? (
        <div className="cx-alert cx-alert--info" role="status">
          {toast}
        </div>
      ) : null}

      <section className="cx-panel">
        <h2>Recovery phrase status</h2>
        <div className="cx-row">
          <div>
            <strong>Verification</strong>
            <p className="cx-meta">Real backups cannot be verified on the web.</p>
          </div>
          <StatusBadge status="pending" label="Practice only" />
        </div>
        <div className="cx-row">
          <div>
            <strong>Backup reminders</strong>
            <p className="cx-meta">Save a reminder preference on this device.</p>
          </div>
          <Switch
            checked={reminderOn}
            onCheckedChange={(v) => patch({ reminderEnabled: v })}
            aria-label="Backup reminders"
          />
        </div>
        <div className="cx-warn" style={{ marginTop: '0.75rem' }}>
          <strong>How verification works</strong>
          <p>Practice does not create a backup or verify access to a wallet.</p>
        </div>
        <div className="cx-platform__actions">
          <Link href="/wallets/recovery" className="cx-btn cx-btn--primary">
            Start recovery rehearsal
          </Link>
        </div>
      </section>

      <section className="cx-panel">
        <h2>Stay safe</h2>
        <div className="cx-alert cx-alert--info">
          <strong>Never share your phrase</strong>
          <p>
            Auvora never asks for your recovery phrase in chat, email, or dApp popups. Keep offline
            copies in separate places. Hardware wallets keep keys offline.
          </p>
        </div>
        <div className="cx-warn" style={{ marginTop: '0.75rem' }}>
          <strong>If you lose this device</strong>
          <p>Use only a trusted wallet app for recovery. Never send recovery words to support.</p>
        </div>
      </section>
    </PlatformShell>
  );
}

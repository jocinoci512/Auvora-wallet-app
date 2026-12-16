'use client';

import { Alert, Button, Switch } from '@auvora/ui';
import Link from 'next/link';
import { useEffect, useState, type ReactElement } from 'react';
import { clearAssistantHistoryStorage } from '../../lib/insights/demo';
import {
  getIntelligencePrefs,
  setIntelligencePrefs,
  GUIDANCE_DISCLAIMER,
  type GuidanceLevel,
  type IntelligencePrefs,
} from '../../lib/intelligence/guidance';
import { getPrivacyPrefs, setPrivacyPrefs, type PrivacyPrefs } from '../../lib/settings/prefs';
import { getSecurityPrefs, setSecurityPrefs } from '../../lib/wallet-experience/security-prefs';
import { useTimedToast } from '../../lib/settings/use-timed-toast';
import { signOut } from '../../lib/auth/session';
import { settingsFetch } from '../../lib/settings/api';
import { PlatformShell } from '../platform/PlatformShell';
import { SettingsSectionNav } from './SettingsSectionNav';

export function PrivacyCenterExperience(): ReactElement {
  const [prefs, setPrefs] = useState<PrivacyPrefs>(() => getPrivacyPrefs());
  const [intel, setIntel] = useState<IntelligencePrefs>(() => getIntelligencePrefs());
  const [hideSensitiveInfo, setHideSensitiveInfo] = useState(false);
  const [notificationPrivacy, setNotificationPrivacy] = useState(true);
  const [clipboardTimeoutSeconds, setClipboardTimeoutSeconds] = useState(30);
  const { toast, showToast } = useTimedToast(1600);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [deletePassword, setDeletePassword] = useState('');
  const [deleteConfirm, setDeleteConfirm] = useState('');
  const [deleteBusy, setDeleteBusy] = useState(false);
  const [deleteError, setDeleteError] = useState<string | null>(null);

  useEffect(() => {
    setPrefs(getPrivacyPrefs());
    setIntel(getIntelligencePrefs());
    const sec = getSecurityPrefs();
    setHideSensitiveInfo(sec.hideSensitiveInfo);
    setNotificationPrivacy(sec.notificationPrivacy);
    setClipboardTimeoutSeconds(sec.clipboardTimeoutSeconds);
  }, []);

  function patch(next: Partial<PrivacyPrefs>): void {
    const saved = setPrivacyPrefs(next);
    setPrefs(saved);
    showToast('Privacy preference updated');
  }

  function patchIntel(next: Partial<IntelligencePrefs>): void {
    const saved = setIntelligencePrefs(next);
    setIntel(saved);
    showToast('Guidance preference updated');
  }

  return (
    <PlatformShell
      title="Privacy Center"
      subtitle="Analytics, Assistant, crash reporting, cookies, personalization, and data controls."
      reassure="Privacy choices are local first — share only what you intend to share."
      backHref="/settings"
      backLabel="Settings"
      nav={<SettingsSectionNav current="/settings/privacy" />}
    >
      {toast ? (
        <Alert tone="success" title="Saved">
          {toast}
        </Alert>
      ) : null}

      <section className="cx-panel">
        <h2>Wallet privacy</h2>
        <div className="cx-row">
          <div>
            <strong>Hide sensitive information</strong>
            <p className="cx-meta">Reduce visible account details on shared or public screens.</p>
          </div>
          <Switch
            checked={hideSensitiveInfo}
            onCheckedChange={(v) => {
              setSecurityPrefs({ hideSensitiveInfo: v });
              setHideSensitiveInfo(v);
              showToast('Wallet privacy updated');
            }}
            aria-label="Hide sensitive information"
          />
        </div>
        <div className="cx-row">
          <div>
            <strong>Notification privacy</strong>
            <p className="cx-meta">
              Hide balances and detailed amounts in notifications when possible.
            </p>
          </div>
          <Switch
            checked={notificationPrivacy}
            onCheckedChange={(v) => {
              setSecurityPrefs({ notificationPrivacy: v });
              setNotificationPrivacy(v);
              showToast('Notification privacy updated');
            }}
            aria-label="Notification privacy"
          />
        </div>
        <div className="cx-row">
          <div>
            <strong>Clipboard timeout</strong>
            <p className="cx-meta">Clear copied sensitive values after a short delay.</p>
          </div>
          <label className="cx-field" style={{ maxWidth: 108 }}>
            <span className="cx-sr-only">Clipboard timeout seconds</span>
            <input
              type="number"
              min={15}
              max={120}
              step={15}
              value={clipboardTimeoutSeconds}
              onChange={(e) => setClipboardTimeoutSeconds(Number(e.target.value) || 30)}
              onBlur={() => {
                const next = Math.min(120, Math.max(15, clipboardTimeoutSeconds));
                setClipboardTimeoutSeconds(next);
                setSecurityPrefs({ clipboardTimeoutSeconds: next });
                showToast('Clipboard timeout updated');
              }}
            />
          </label>
        </div>
      </section>

      <section className="cx-panel">
        <h2>Data preferences</h2>
        <div className="cx-row">
          <div>
            <strong>Analytics</strong>
            <p className="cx-meta">
              Unavailable in Version 1.0 Alpha — no analytics SDK is wired; nothing leaves this
              device.
            </p>
          </div>
          <Switch checked={false} disabled aria-label="Analytics preferences" />
        </div>
        <div className="cx-row">
          <div>
            <strong>Crash reporting</strong>
            <p className="cx-meta">
              Not available in Version 1.0 Alpha. No crash SDK is wired — nothing leaves this
              browser even if the preference was previously enabled.
            </p>
          </div>
          <Switch
            checked={false}
            disabled
            aria-label="Crash reporting unavailable in Version 1.0 Alpha"
          />
        </div>
        <div className="cx-row">
          <div>
            <strong>Personalization</strong>
            <p className="cx-meta">Tailor discovery and recommendations to your activity.</p>
          </div>
          <Switch
            checked={prefs.personalization}
            onCheckedChange={(v) => patch({ personalization: v })}
            aria-label="Personalization options"
          />
        </div>
      </section>

      <section className="cx-panel">
        <h2>Auvora Intelligence</h2>
        <p className="cx-meta">
          Guidance appears in context — fees, security prompts, portfolio notes — not as a chatbot
          takeover. {GUIDANCE_DISCLAIMER}
        </p>
        <label className="cx-field">
          <span>Guidance level</span>
          <select
            value={intel.guidanceLevel}
            onChange={(e) => patchIntel({ guidanceLevel: e.target.value as GuidanceLevel })}
            aria-label="Guidance level"
          >
            <option value="minimal">Less guidance — security and failures only</option>
            <option value="balanced">Balanced (recommended)</option>
            <option value="full">More guidance — extra educational hints</option>
          </select>
        </label>
        <div className="cx-row">
          <div>
            <strong>Educational hints</strong>
            <p className="cx-meta">
              Optional tips after key moments (import, biometrics, first transfer).
            </p>
          </div>
          <Switch
            checked={intel.educationalHints}
            onCheckedChange={(v) => patchIntel({ educationalHints: v })}
            aria-label="Educational hints"
          />
        </div>
        <div className="cx-row">
          <div>
            <strong>Allow external AI services</strong>
            <p className="cx-meta">
              Off by default. When off, guidance stays on this device and never sends wallet data to
              external AI.
            </p>
          </div>
          <Switch
            checked={intel.allowExternalAi}
            onCheckedChange={(v) => patchIntel({ allowExternalAi: v })}
            aria-label="Allow external AI services"
          />
        </div>
        <div className="cx-row">
          <div>
            <strong>In-app Q&amp;A surface</strong>
            <p className="cx-meta">
              Allow the optional on-device question matcher (never moves funds).
            </p>
          </div>
          <Switch
            checked={prefs.aiAssistant}
            onCheckedChange={(v) => patch({ aiAssistant: v })}
            aria-label="Auvora Intelligence Q and A"
          />
        </div>
        <div className="cx-row">
          <div>
            <strong>Keep local Q&amp;A history</strong>
            <p className="cx-meta">
              Store recent questions on this device only. Turning this off clears stored history.
            </p>
          </div>
          <Switch
            checked={prefs.aiChatHistory}
            onCheckedChange={(v) => {
              if (!v) clearAssistantHistoryStorage();
              patch({ aiChatHistory: v });
            }}
            aria-label="Local Q and A history"
          />
        </div>
        <div className="cx-platform__actions">
          <a className="cx-btn cx-btn--ghost" href="/assistant">
            Open Q&amp;A
          </a>
          <a className="cx-btn cx-btn--ghost" href="/learn">
            Learning Center
          </a>
        </div>
      </section>

      <section className="cx-panel">
        <h2>Cookies (web)</h2>
        <div className="cx-row">
          <div>
            <strong>Essential cookies</strong>
            <p className="cx-meta">Required for session and security — always on.</p>
          </div>
          <Switch checked={prefs.cookiesEssential} disabled aria-label="Essential cookies" />
        </div>
        <div className="cx-row">
          <div>
            <strong>Analytics cookies</strong>
            <p className="cx-meta">Optional measurement cookies for the web app.</p>
          </div>
          <Switch
            checked={prefs.cookiesAnalytics}
            onCheckedChange={(v) => patch({ cookiesAnalytics: v })}
            aria-label="Analytics cookies"
          />
        </div>
      </section>

      <section className="cx-panel">
        <h2>Policy & data</h2>
        <div className="cx-platform__actions">
          <Link href="/legal/privacy" className="cx-btn cx-btn--primary">
            Privacy policy
          </Link>
          <Link href="/legal/terms" className="cx-btn cx-btn--ghost">
            Terms of use
          </Link>
          <Link href="/trust" className="cx-btn cx-btn--ghost">
            Trust & transparency
          </Link>
          <Button
            type="button"
            variant="secondary"
            onClick={() => {
              showToast(
                'Data export is not available in Version 1.0 Alpha — use Alpha feedback if you need help',
                2200,
              );
            }}
          >
            Export my data
          </Button>
          <Button type="button" variant="danger" onClick={() => setConfirmDelete(true)}>
            Delete account
          </Button>
        </div>
        {confirmDelete ? (
          <form
            onSubmit={(event) => {
              event.preventDefault();
              setDeleteBusy(true);
              setDeleteError(null);
              void settingsFetch('/api/v1/me', {
                method: 'DELETE',
                body: JSON.stringify({
                  currentPassword: deletePassword,
                  confirmation: deleteConfirm,
                }),
              })
                .then(async () => {
                  setDeletePassword('');
                  await signOut();
                  window.location.assign('/auth/login');
                })
                .catch(() => {
                  setDeleteError(
                    'Account was not deleted. Check your password and type DELETE to confirm.',
                  );
                })
                .finally(() => setDeleteBusy(false));
            }}
          >
            <Alert tone="warn" title="Delete this Auvora account">
              This removes the account and eligible cloud data. It does not delete a wallet that
              lives only on your device, and it does not ask for a recovery phrase.
              <label className="cx-field" style={{ marginTop: '0.75rem' }}>
                <span>Current password</span>
                <input
                  type="password"
                  value={deletePassword}
                  onChange={(e) => setDeletePassword(e.target.value)}
                  autoComplete="current-password"
                  required
                />
              </label>
              <label className="cx-field">
                <span>Type DELETE to confirm</span>
                <input
                  value={deleteConfirm}
                  onChange={(e) => setDeleteConfirm(e.target.value)}
                  autoComplete="off"
                  required
                />
              </label>
              {deleteError ? <p role="alert">{deleteError}</p> : null}
              <div className="cx-platform__actions" style={{ marginTop: '0.75rem' }}>
                <Button type="submit" size="sm" variant="danger" disabled={deleteBusy}>
                  {deleteBusy ? 'Deleting…' : 'Delete account'}
                </Button>
                <Button
                  type="button"
                  size="sm"
                  variant="ghost"
                  onClick={() => setConfirmDelete(false)}
                >
                  Cancel
                </Button>
              </div>
            </Alert>
          </form>
        ) : null}
      </section>
    </PlatformShell>
  );
}

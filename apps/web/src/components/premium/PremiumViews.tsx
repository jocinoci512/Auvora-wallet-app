/** Presentational frontend components. Preserve existing authentication, vault, API and transfer controllers. */
import type { ReactNode } from 'react';

export type NavItem = { label: string; href: string; icon: IconName };
export type IconName =
  | 'home'
  | 'wallet'
  | 'activity'
  | 'shield'
  | 'settings'
  | 'arrow-up'
  | 'arrow-down'
  | 'globe'
  | 'chart'
  | 'link'
  | 'help'
  | 'bell'
  | 'eye'
  | 'user'
  | 'check'
  | 'arrow-right';
const paths: Record<IconName, ReactNode> = {
  home: (
    <>
      <rect x="3" y="3" width="7" height="7" rx="1.5" />
      <rect x="14" y="3" width="7" height="7" rx="1.5" />
      <rect x="3" y="14" width="7" height="7" rx="1.5" />
      <rect x="14" y="14" width="7" height="7" rx="1.5" />
    </>
  ),
  wallet: (
    <>
      <rect x="3" y="5" width="18" height="15" rx="3" />
      <path d="M3 8V5l13-3v3M16 11h5v5h-5a2.5 2.5 0 0 1 0-5Z" />
    </>
  ),
  activity: (
    <>
      <path d="M3 12h4l3-7 4 14 3-7h4" />
    </>
  ),
  shield: (
    <>
      <path d="M12 3 21 6v6c0 5-5 8-9 10-4-2-9-5-9-10V6Z" />
      <path d="m8 12 3 3 5-6" />
    </>
  ),
  settings: (
    <>
      <circle cx="12" cy="12" r="3" />
      <path d="m10 3 4 0 1 3 3 1 3 3v4l-3 1-1 3-3 3h-4l-1-3-3-1-3-3v-4l3-1 1-3Z" />
    </>
  ),
  'arrow-up': (
    <>
      <path d="M7 17 17 7M7 7h10v10" />
    </>
  ),
  'arrow-down': (
    <>
      <path d="M17 7 7 17M7 7v10h10" />
    </>
  ),
  globe: (
    <>
      <circle cx="12" cy="12" r="9" />
      <ellipse cx="12" cy="12" rx="4" ry="9" />
      <path d="M3 12h18" />
    </>
  ),
  chart: (
    <>
      <path d="M4 4v16h16M7 15l4-5 4 3 5-7" />
    </>
  ),
  link: (
    <>
      <path
        d="m10 13 4-4M8 16l-1 1a4 4 0 0 1-6-6l4-4a4 4 0 0 1 6 0M16 8l1-1a4 4 0 0 1 6 6l-4 4a4 4 0 0 1-6 0"
        transform="translate(1 0) scale(.92)"
      />
    </>
  ),
  help: (
    <>
      <circle cx="12" cy="12" r="9" />
      <path d="M9 9a3 3 0 1 1 5 2c-1 1-2 1-2 3m0 3h.01" />
    </>
  ),
  bell: (
    <>
      <path d="M18 8a6 6 0 0 0-12 0c0 6-3 7-3 9h18c0-2-3-3-3-9m-9 12a3 3 0 0 0 6 0" />
    </>
  ),
  eye: (
    <>
      <path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12Z" />
      <circle cx="12" cy="12" r="3" />
    </>
  ),
  user: (
    <>
      <circle cx="12" cy="8" r="4" />
      <path d="M4 21v-2a8 8 0 0 1 16 0v2" />
    </>
  ),
  check: <path d="m5 12 5 5L20 7" />,
  'arrow-right': <path d="M4 12h16m-6-6 6 6-6 6" />,
};
export function Icon({ name }: { name: IconName }) {
  return (
    <svg
      className="icon"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.65"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      {paths[name]}
    </svg>
  );
}
export function Brand({ logo }: { logo?: ReactNode }) {
  return (
    <a className="brand" href="/" aria-label="Auvora Wallet home">
      {logo ?? (
        <>
          <svg
            className="brand-glyph"
            width="29"
            height="29"
            viewBox="0 0 32 32"
            fill="none"
            aria-hidden="true"
          >
            <path d="M4 27 16 4l5 9-8 14H4Z" fill="currentColor" />
            <path d="m23 16 6 11h-9l-3-6 4-7Z" fill="currentColor" opacity=".6" />
          </svg>
          <span>
            auvora<small>WALLET</small>
          </span>
        </>
      )}
    </a>
  );
}
const marketingLinks = [
  { label: 'Product', href: '/#features' },
  { label: 'Security', href: '/#security' },
  { label: 'Networks', href: '/#networks' },
  { label: 'Learn', href: '/learn' },
];
export function MarketingNav({
  logo,
  themeControl,
}: {
  logo?: ReactNode;
  themeControl?: ReactNode;
}) {
  return (
    <header className="nav">
      <div className="wrap nav-inner">
        <Brand logo={logo} />
        <nav className="nav-links" aria-label="Primary">
          {marketingLinks.map((x) => (
            <a key={x.href} href={x.href}>
              {x.label}
            </a>
          ))}
        </nav>
        <div className="actions">
          <a className="btn ghost desktop-only" href="/auth/login">
            Sign in
          </a>
          <a className="btn primary" href="/wallets/onboarding">
            Open wallet <Icon name="arrow-right" />
          </a>
          {themeControl}
          <details className="mobile-menu">
            <summary>Menu</summary>
            <nav aria-label="Mobile navigation">
              {marketingLinks.map((x) => (
                <a key={x.href} href={x.href}>
                  {x.label}
                </a>
              ))}
              <a href="/auth/login">Sign in</a>
            </nav>
          </details>
        </div>
      </div>
    </header>
  );
}
export function MarketingFooter({ logo }: { logo?: ReactNode }) {
  return (
    <footer className="footer">
      <div className="wrap">
        <div>
          <Brand logo={logo} />
          <p className="muted fine">
            A self-custody wallet experience. Network and transaction availability depend on the
            current release.
          </p>
        </div>
        <nav className="footer-links" aria-label="Footer">
          <a href="/learn">Learn</a>
          <a href="/company">Company</a>
          <a href="/help">Help</a>
          <a href="/trust">Trust center</a>
          <a href="/status">Status</a>
          <a href="/legal/privacy">Privacy</a>
          <a href="/legal/terms">Terms</a>
          <a href="/account-deletion">Account deletion</a>
        </nav>
      </div>
    </footer>
  );
}
export type AssetRow = {
  id: string;
  name: string;
  symbol: string;
  network: string;
  quantity: string;
  value: string;
  change?: string;
  href?: string;
  icon?: ReactNode;
};
export type ActivityRow = {
  id: string;
  title: string;
  subtitle: string;
  amount: string;
  incoming?: boolean | null;
  href?: string;
};
export function Coin({ symbol, artwork }: { symbol: string; artwork?: ReactNode }) {
  const code = symbol.toLowerCase();
  return (
    <span
      className={`coin ${['btc', 'eth', 'usdt', 'usdc', 'bnb', 'pol', 'trx'].includes(code) ? code : ''}`}
      aria-hidden="true"
    >
      {artwork ??
        (code === 'btc' ? (
          '₿'
        ) : code === 'eth' ? (
          <svg viewBox="0 0 24 24" fill="currentColor">
            <path d="m12 2 7 10-7 4-7-4 7-10Zm0 16 7-4-7 8-7-8 7 4Z" />
          </svg>
        ) : code === 'usdt' ? (
          '₮'
        ) : code === 'usdc' ? (
          '$'
        ) : code === 'bnb' ? (
          <svg viewBox="0 0 24 24" fill="currentColor">
            <path d="M12 3 15 6 12 9 9 6 12 3Zm0 6 3 3-3 3-3-3 3-3Zm-6 3 3 3-3 3-3-3 3-3Zm12 0 3 3-3 3-3-3 3-3Zm-6 3 3 3-3 3-3-3 3-3Z" />
          </svg>
        ) : code === 'pol' || code === 'matic' ? (
          <svg viewBox="0 0 24 24" fill="currentColor">
            <path d="m12 3 8 4.5v9L12 21l-8-4.5v-9L12 3Z" />
          </svg>
        ) : code === 'trx' ? (
          <svg viewBox="0 0 24 24" fill="currentColor">
            <path d="M4 6h16l-6 12H8L4 6Z" />
          </svg>
        ) : (
          symbol.slice(0, 1)
        ))}
    </span>
  );
}
export function AssetList({ assets }: { assets: AssetRow[] }) {
  return (
    <ul className="asset-list">
      {assets.map((a) => (
        <li key={a.id}>
          {a.href ? (
            <a className="asset-row" href={a.href}>
              <Coin symbol={a.symbol} artwork={a.icon} />
              <span className="asset-label">
                <strong>{a.name}</strong>
                <small>
                  {a.quantity} · {a.network}
                </small>
              </span>
              <span className="asset-value">
                <strong>{a.value}</strong>
                {a.change && <small>{a.change}</small>}
              </span>
            </a>
          ) : (
            <div className="asset-row">
              <Coin symbol={a.symbol} artwork={a.icon} />
              <span className="asset-label">
                <strong>{a.name}</strong>
                <small>
                  {a.quantity} · {a.network}
                </small>
              </span>
              <span className="asset-value">
                <strong>{a.value}</strong>
                {a.change && <small>{a.change}</small>}
              </span>
            </div>
          )}
        </li>
      ))}
    </ul>
  );
}
export function TrendChart({ points, demo = false }: { points: number[]; demo?: boolean }) {
  const valid = points.length >= 2 && points.every(Number.isFinite);
  if (!valid) return <div className="chart-empty">Portfolio history is not available yet.</div>;
  const lo = Math.min(...points),
    hi = Math.max(...points),
    range = hi - lo || 1;
  const coords = points.map(
    (v, i) =>
      `${((i / (points.length - 1)) * 460 + 5).toFixed(2)},${(132 - ((v - lo) / range) * 112).toFixed(2)}`,
  );
  return (
    <div>
      <svg
        className="chart"
        viewBox="0 0 470 150"
        role="img"
        aria-label={
          demo ? 'Illustrative portfolio chart, not actual performance' : 'Portfolio history chart'
        }
        preserveAspectRatio="none"
      >
        {[30, 75, 120].map((y) => (
          <line
            key={y}
            x1="0"
            x2="470"
            y1={y}
            y2={y}
            stroke="currentColor"
            opacity=".15"
            strokeDasharray="3 5"
          />
        ))}
        <polygon points={`5,150 ${coords.join(' ')} 465,150`} fill="currentColor" opacity=".09" />
        <polyline
          points={coords.join(' ')}
          fill="none"
          stroke="currentColor"
          strokeWidth="2.4"
          strokeLinejoin="round"
          strokeLinecap="round"
          vectorEffect="non-scaling-stroke"
        />
      </svg>
      {demo && <p className="fine muted">Illustrative chart · not actual performance</p>}
    </div>
  );
}
// ONLY for the public illustrative preview / offline design reference. Never feed this to live dashboards.
export const DEMO_ASSETS: AssetRow[] = [
  {
    id: 'd-btc',
    name: 'Bitcoin',
    symbol: 'BTC',
    network: 'Bitcoin',
    quantity: '0.15 BTC',
    value: '$12,450.00',
  },
  {
    id: 'd-eth',
    name: 'Ethereum',
    symbol: 'ETH',
    network: 'Ethereum',
    quantity: '2.80 ETH',
    value: '$8,210.42',
  },
  {
    id: 'd-usdt',
    name: 'Tether',
    symbol: 'USDT',
    network: 'Tron',
    quantity: '3,920 USDT',
    value: '$3,920.00',
  },
];
export const DEMO_POINTS = [
  18, 22, 20, 26, 24, 30, 29, 27, 34, 32, 39, 35, 42, 39, 44, 41, 47, 45, 52, 48, 55,
];
export function MarketingHome() {
  return (
    <>
      <section className="wrap hero">
        <div>
          <span className="eyebrow">Self-custody, thoughtfully designed</span>
          <h1>
            Your assets.
            <br />
            Your keys.
            <br />
            <span>Your freedom.</span>
          </h1>
          <p className="lede">
            Auvora is a self-custody wallet for Android. Use the web companion to follow public
            addresses, explore markets and manage your account.
          </p>
          <div className="actions">
            <a className="btn primary" href="/wallets/onboarding">
              Explore Auvora <Icon name="arrow-right" />
            </a>
            <a className="btn ghost" href="/#security">
              How it works
            </a>
          </div>
          <p className="fine muted">
            Private alpha · No deposits or live transfers. The browser never creates keys or signs
            transactions.
          </p>
        </div>
        <div className="preview-card">
          <div className="mini-header">
            <strong>Personal portfolio</strong>
            <span className="chip">DEMO</span>
          </div>
          <div className="balance-top">
            <div>
              <p className="fine muted">Illustrative balance</p>
              <div className="amount">$24,580.42</div>
            </div>
            <span className="chip">Preview</span>
          </div>
          <TrendChart points={DEMO_POINTS} demo />
          <AssetList assets={DEMO_ASSETS} />
        </div>
      </section>
      <section id="networks" className="network-strip">
        <div className="wrap">
          <div>
            <strong>Initial network scope</strong>
            <p className="fine muted">Under evaluation for Android.</p>
          </div>
          <div className="networks">
            {(
              [
                { symbol: 'BTC', name: 'Bitcoin' },
                { symbol: 'ETH', name: 'Ethereum' },
                { symbol: 'BNB', name: 'BNB Chain' },
                { symbol: 'POL', name: 'Polygon' },
                { symbol: 'TRX', name: 'Tron' },
              ] satisfies { symbol: string; name: string }[]
            ).map((network) => (
              <span className="network" key={network.symbol}>
                <Coin symbol={network.symbol} />
                {network.name}
              </span>
            ))}
          </div>
        </div>
      </section>
      <section className="section" id="features">
        <div className="wrap">
          <div className="section-intro">
            <span className="eyebrow">Less complexity. More clarity.</span>
            <h2>Designed for the way you manage crypto.</h2>
            <p>
              One cohesive experience, from understanding your portfolio to reviewing a transfer.
            </p>
          </div>
          <div className="feature-grid">
            {(
              [
                {
                  icon: 'chart',
                  title: 'A clear portfolio',
                  body: 'See your assets by network, track available balances, and understand changes without clutter.',
                },
                {
                  icon: 'shield',
                  title: 'Self-custody by design',
                  body: 'Keep control of your wallet keys. Account access and wallet authorization are separate.',
                },
                {
                  icon: 'activity',
                  title: 'Know every transaction',
                  body: 'Review recipients, amounts and network fees. Follow transaction status when supported.',
                },
              ] satisfies { icon: IconName; title: string; body: string }[]
            ).map((f) => (
              <article className="card" key={f.title}>
                <div className="feature-icon">
                  <Icon name={f.icon} />
                </div>
                <h3>{f.title}</h3>
                <p>{f.body}</p>
              </article>
            ))}
          </div>
        </div>
      </section>
      <section className="section" id="security">
        <div className="wrap split">
          <div className="section-intro">
            <span className="eyebrow">Control comes first</span>
            <h2>Security should be understandable.</h2>
            <p>
              Your account is not the same as your wallet. Know what you are approving and what you
              need to keep safe.
            </p>
            <div className="actions" style={{ marginTop: 20 }}>
              <a className="btn ghost" href="/trust">
                Explore the trust center <Icon name="arrow-right" />
              </a>
            </div>
          </div>
          <div className="security-panel">
            <h3>Before you use a wallet</h3>
            <ul>
              <li>Protect your recovery phrase and never share it with support.</li>
              <li>Confirm the asset, network, recipient and fee before authorizing a transfer.</li>
              <li>Only use features explicitly available in your current release.</li>
            </ul>
          </div>
        </div>
      </section>
      <section className="section">
        <div className="wrap split">
          <div className="section-intro">
            <span className="eyebrow">Learn with confidence</span>
            <h2>Understand the technology behind your assets.</h2>
            <p>
              Explore self-custody, network fees and wallet safety in clear, practical language.
            </p>
          </div>
          <div className="security-panel">
            <h3>Start with the essentials</h3>
            <p className="muted">
              Learn how wallets, addresses and recovery phrases work before making a transfer.
            </p>
            <div className="actions" style={{ marginTop: 20 }}>
              <a className="btn primary" href="/learn">
                Visit the learning center <Icon name="arrow-right" />
              </a>
            </div>
          </div>
        </div>
      </section>
    </>
  );
}
export const CUSTOMER_NAV: NavItem[] = [
  { label: 'Overview', href: '/dashboard', icon: 'home' },
  { label: 'Assets', href: '/portfolio', icon: 'wallet' },
  { label: 'Activity', href: '/activity', icon: 'activity' },
  { label: 'Markets', href: '/market', icon: 'chart' },
  { label: 'Connections', href: '/connections', icon: 'link' },
  { label: 'Security', href: '/settings/security', icon: 'shield' },
  { label: 'Settings', href: '/settings', icon: 'settings' },
];
export function WorkspaceShell({
  children,
  nav,
  current,
  logo,
  tools,
  account,
  sideFooter,
  mobileNav,
}: {
  children: ReactNode;
  nav: NavItem[];
  current: string;
  logo?: ReactNode;
  tools?: ReactNode;
  account?: ReactNode;
  sideFooter?: ReactNode;
  mobileNav?: NavItem[];
}) {
  const link = (x: NavItem) => (
    <a
      key={x.href}
      className={`side-link${current === x.href ? ' active' : ''}`}
      href={x.href}
      aria-current={current === x.href ? 'page' : undefined}
    >
      <Icon name={x.icon} />
      {x.label}
    </a>
  );
  return (
    <div className="workspace">
      <aside className="sidebar">
        <Brand logo={logo} />
        <nav aria-label="Workspace" className="side-group">
          <span className="eyebrow">Workspace</span>
          {nav.map(link)}
        </nav>
        <div className="side-footer">
          {sideFooter ?? <p className="fine muted">Self-custody workspace</p>}
        </div>
      </aside>
      <div className="workspace-main">
        <header className="topbar">
          <div>{account ?? <strong>Wallet workspace</strong>}</div>
          <div className="tools">{tools}</div>
        </header>
        <main className="content" id="main-content" tabIndex={-1}>
          {children}
        </main>
      </div>
      <nav className="mobile-tabs" aria-label="Mobile workspace">
        {(mobileNav ?? nav.slice(0, 4)).map((x) => (
          <a
            key={x.href}
            href={x.href}
            aria-current={current === x.href ? 'page' : undefined}
            className={current === x.href ? 'active' : undefined}
          >
            <Icon name={x.icon} />
            {x.label}
          </a>
        ))}
        {nav.length > (mobileNav ?? nav.slice(0, 4)).length && (
          <details className="mobile-more">
            <summary>
              <Icon name="settings" />
              More
            </summary>
            <div>
              {nav
                .filter((x) => !(mobileNav ?? nav.slice(0, 4)).some((m) => m.href === x.href))
                .map(link)}
            </div>
          </details>
        )}
      </nav>
    </div>
  );
}
export type DashboardModel = {
  mode: 'demo' | 'live' | 'empty' | 'loading' | 'unavailable';
  total: string | null;
  updatedLabel?: string;
  notice?: string;
  assets: AssetRow[];
  activity: ActivityRow[];
  history: number[];
  walletLabel: string;
  walletDescription: string;
  sendHref?: string;
  receiveHref?: string;
  manageHref?: string;
  activityStatus?: string;
  hideBalances?: boolean;
  hideControl?: ReactNode;
};
export function PortfolioDashboard({ model: m }: { model: DashboardModel }) {
  const demo = m.mode === 'demo';
  const masked = m.hideBalances === true;
  const assets = masked
    ? m.assets.map((a) => ({ ...a, quantity: '••••', value: '••••', change: undefined }))
    : m.assets;
  return (
    <>
      <div className="page-title">
        <div>
          <h1>Overview</h1>
          <p>Your digital assets at a glance.</p>
        </div>
        <a className="btn ghost" href={m.manageHref ?? '/wallets'}>
          <Icon name="wallet" /> Manage wallets
        </a>
      </div>
      {(demo || m.notice) && (
        <div className="notice" role="status">
          {demo
            ? 'Demonstration workspace — balances, history and activity are fictional.'
            : m.notice}
        </div>
      )}
      <div className="portfolio-grid">
        <div className="card portfolio-card">
          <div className="balance-top">
            <div>
              <p className="fine muted">Total portfolio {demo ? '· Demo' : ''}</p>
              <div className="amount">
                {m.mode === 'loading' ? 'Loading…' : masked ? '••••••' : (m.total ?? '—')}
              </div>
              <p className="fine muted">
                {m.updatedLabel ??
                  (demo
                    ? 'Illustrative balance'
                    : m.mode === 'unavailable'
                      ? 'Balance unavailable'
                      : '')}
              </p>
            </div>
            {m.hideControl}
          </div>
          <TrendChart
            points={!masked && (m.mode === 'live' || demo) ? m.history : []}
            demo={demo && !masked}
          />
          <div className="quick-actions">
            {m.sendHref && !demo ? (
              <a className="btn primary" href={m.sendHref}>
                <Icon name="arrow-up" /> Send
              </a>
            ) : (
              <button className="btn primary" disabled>
                <Icon name="arrow-up" /> Send
              </button>
            )}
            {m.receiveHref && !demo ? (
              <a className="btn ghost" href={m.receiveHref}>
                <Icon name="arrow-down" /> Receive
              </a>
            ) : (
              <button className="btn ghost" disabled>
                <Icon name="arrow-down" /> Receive
              </button>
            )}
          </div>
          <p className="fine muted">
            {demo
              ? 'Example actions are disabled in this preview.'
              : 'Sending and receiving are disabled in this private alpha.'}
          </p>
        </div>
        <div className="card">
          <div className="card-head">
            <h2>Your wallet</h2>
            <span className="chip">{demo ? 'Demo' : 'Wallet'}</span>
          </div>
          <div className="wallet-summary">
            <div className="feature-icon">
              <Icon name="wallet" />
            </div>
            <div>
              <strong>{m.walletLabel}</strong>
              <p className="fine muted">{m.walletDescription}</p>
            </div>
          </div>
          <p className="fine muted">
            Your account and wallet keys are separate. Never share a recovery phrase.
          </p>
          <div className="actions" style={{ marginTop: 18 }}>
            <a className="btn ghost" href="/settings/security">
              <Icon name="shield" /> Security center
            </a>
          </div>
        </div>
        <div className="card">
          <div className="card-head">
            <h2>Your assets</h2>
            <a href="/portfolio">View all</a>
          </div>
          {m.assets.length ? (
            <AssetList assets={assets} />
          ) : (
            <p>
              {m.mode === 'loading'
                ? 'Loading assets…'
                : m.mode === 'unavailable'
                  ? 'Asset balances are unavailable.'
                  : 'No assets to display.'}
            </p>
          )}
        </div>
        <div className="card">
          <div className="card-head">
            <h2>Recent activity</h2>
            <a href="/activity">View all</a>
          </div>
          {m.activity.length ? (
            m.activity.map((a) => (
              <div className="activity-row" key={a.id}>
                <span className="feature-icon">
                  <Icon
                    name={
                      a.incoming === true
                        ? 'arrow-down'
                        : a.incoming === false
                          ? 'arrow-up'
                          : 'activity'
                    }
                  />
                </span>
                <div className="event">
                  {a.href ? (
                    <a href={a.href}>
                      <strong>{a.title}</strong>
                    </a>
                  ) : (
                    <strong>{a.title}</strong>
                  )}
                  <small>{a.subtitle}</small>
                </div>
                <strong
                  className={
                    a.incoming === true ? 'positive' : a.incoming === false ? 'negative' : undefined
                  }
                >
                  {masked ? '••••' : a.amount}
                </strong>
              </div>
            ))
          ) : (
            <p>{m.activityStatus ?? 'Activity is not available yet.'}</p>
          )}
        </div>
      </div>
    </>
  );
}
export function AuthFrame({
  title,
  description,
  children,
  footer,
  logo,
  themeControl,
}: {
  title: string;
  description: string;
  children: ReactNode;
  footer?: ReactNode;
  logo?: ReactNode;
  themeControl?: ReactNode;
}) {
  return (
    <div className="auth-page">
      <aside className="auth-aside">
        <Brand logo={logo} />
        <div>
          <span className="eyebrow">Clarity. Control. Confidence.</span>
          <h2>Your wallet is yours. Always.</h2>
          <div className="auth-side-info">
            <p className="muted">
              Your Auvora account manages identity and preferences. Wallet keys and transaction
              authorization remain separate.
            </p>
            <p>
              <Icon name="shield" /> Never share your recovery phrase.
            </p>
          </div>
        </div>
        <p className="fine muted">Auvora Wallet · Self-custody</p>
      </aside>
      <main className="auth-main" id="main-content" tabIndex={-1}>
        <div className="auth-inner">
          <div
            className="actions"
            style={{ justifyContent: 'space-between', alignItems: 'center' }}
          >
            <Brand logo={logo} />
            {themeControl}
          </div>
          <h1>{title}</h1>
          <p className="muted">{description}</p>
          {children}
          {footer && <div className="auth-foot">{footer}</div>}
        </div>
      </main>
    </div>
  );
}
export function LegalFrame({
  title,
  description,
  children,
  active,
}: {
  title: string;
  description: string;
  children: ReactNode;
  active: string;
}) {
  const pages = [
    { href: '/legal/privacy', label: 'Privacy' },
    { href: '/legal/terms', label: 'Terms of use' },
    { href: '/account-deletion', label: 'Account deletion' },
    { href: '/trust', label: 'Trust center' },
  ];
  return (
    <div className="wrap legal">
      <nav className="legal-nav" aria-label="Legal pages">
        {pages.map((x) => (
          <a
            key={x.href}
            href={x.href}
            className={`side-link${active === x.href ? ' active' : ''}`}
            aria-current={active === x.href ? 'page' : undefined}
          >
            {x.label}
          </a>
        ))}
      </nav>
      <article>
        <span className="eyebrow">Trust & transparency</span>
        <h1>{title}</h1>
        <p className="muted">{description}</p>
        {children}
      </article>
    </div>
  );
}
export type AdminMetric = { label: string; value: string | null; description: string };
export type AdminService = { name: string; status: string; detail: string; healthy?: boolean };
export function AdminOverview({
  metrics,
  services,
  children,
  notice,
}: {
  metrics: AdminMetric[];
  services: AdminService[];
  children?: ReactNode;
  notice?: string;
}) {
  return (
    <>
      <div className="page-title">
        <div>
          <h1>Operations overview</h1>
          <p>Account activity, security and service status.</p>
        </div>
      </div>
      {notice && (
        <div className="notice warning" role="status">
          {notice}
        </div>
      )}
      <div className="metric-grid">
        {metrics.map((m) => (
          <div className="card" key={m.label}>
            <span className="fine muted">{m.label}</span>
            <div className="metric">{m.value ?? '—'}</div>
            <p className="fine">{m.description}</p>
          </div>
        ))}
      </div>
      <div className="card">
        <div className="card-head">
          <h2>Service health</h2>
        </div>
        <div className="table-wrap">
          <table>
            <thead>
              <tr>
                <th scope="col">Service</th>
                <th scope="col">Status</th>
                <th scope="col">Details</th>
              </tr>
            </thead>
            <tbody>
              {services.map((s) => (
                <tr key={s.name}>
                  <td>{s.name}</td>
                  <td>
                    <span className={`chip${s.healthy ? ' success' : ''}`}>{s.status}</span>
                  </td>
                  <td className="muted">{s.detail}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
      {children}
    </>
  );
}

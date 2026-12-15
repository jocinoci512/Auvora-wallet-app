'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import type { ReactElement } from 'react';
import { Sidebar, BrandLogo } from '@auvora/ui';
import { useAdminIdentity } from '../lib/admin-identity';
import { useAdminNav } from '../lib/admin-nav';
import { hasPermission } from '../lib/admin-rbac';
import { isProductionBuild } from '../lib/api-client';

interface NavItem {
  href: string;
  label: string;
  permission?: string;
}

interface NavGroup {
  label: string;
  items: NavItem[];
}

const NAV_GROUPS: NavGroup[] = [
  {
    label: 'Overview',
    items: [{ href: '/dashboard', label: 'Dashboard', permission: 'health:read' }],
  },
  {
    label: 'Customers',
    items: [
      { href: '/users', label: 'Users', permission: 'users:read' },
      { href: '/wallets', label: 'Wallets', permission: 'wallets:read' },
      { href: '/compliance', label: 'KYC', permission: 'compliance:review' },
    ],
  },
  {
    label: 'Transactions',
    items: [
      {
        href: '/transaction-reviews',
        label: 'Transaction Reviews',
        permission: 'transactions:review:large',
      },
    ],
  },
  {
    label: 'Testing',
    items: [{ href: '/simulation', label: 'Simulation', permission: 'simulation:read' }],
  },
  {
    label: 'Connectivity',
    items: [{ href: '/connections', label: 'Connections', permission: 'connections:read' }],
  },
  {
    label: 'Security',
    items: [
      { href: '/security', label: 'Security Events', permission: 'security:read' },
      { href: '/security/audit', label: 'Audit', permission: 'audit:read' },
    ],
  },
  {
    label: 'System',
    items: [
      { href: '/observability/health', label: 'Health', permission: 'health:read' },
      { href: '/blockchain', label: 'Blockchain', permission: 'blockchain:read' },
    ],
  },
  {
    label: 'Administration',
    items: [
      { href: '/notifications', label: 'Notifications', permission: 'notification:admin' },
      { href: '/operators', label: 'Admin Management', permission: 'admins:read' },
      { href: '/settings', label: 'Settings' },
    ],
  },
];

const DEFERRED: NavItem[] = [
  { href: '/payments', label: 'Payments' },
  { href: '/custody', label: 'Custody' },
  { href: '/analytics', label: 'Analytics' },
  { href: '/observability', label: 'Observability' },
  { href: '/infrastructure', label: 'Infrastructure' },
  { href: '/ai', label: 'AI operations' },
];

function isCurrent(pathname: string, href: string): boolean {
  if (href === '/dashboard' || href === '/') return pathname === '/' || pathname === '/dashboard';
  if (href === '/security') return pathname === '/security';
  if (href === '/observability') {
    return (
      pathname === '/observability' ||
      (pathname.startsWith('/observability/') && !pathname.startsWith('/observability/health'))
    );
  }
  return pathname === href || pathname.startsWith(`${href}/`);
}

function OpsNavIcon({ href }: { href: string }): ReactElement {
  const mark =
    href === '/dashboard' ? (
      <>
        <rect x="3" y="3" width="7" height="7" rx="1" />
        <rect x="14" y="3" width="7" height="7" rx="1" />
        <rect x="3" y="14" width="7" height="7" rx="1" />
        <rect x="14" y="14" width="7" height="7" rx="1" />
      </>
    ) : href === '/users' || href === '/operators' ? (
      <>
        <circle cx="12" cy="8" r="4" />
        <path d="M4 21v-2a8 8 0 0 1 16 0v2" />
      </>
    ) : href === '/wallets' ? (
      <>
        <rect x="3" y="5" width="18" height="15" rx="3" />
        <path d="M16 11h5v5h-5a2.5 2.5 0 0 1 0-5Z" />
      </>
    ) : href.startsWith('/security') || href === '/compliance' ? (
      <>
        <path d="M12 3l8 3v6c0 5-4 8-8 10-4-2-8-5-8-10V6Z" />
        <path d="m8 12 3 3 5-6" />
      </>
    ) : href === '/notifications' ? (
      <path d="M18 8a6 6 0 0 0-12 0c0 6-3 7-3 9h18c0-2-3-3-3-9m-9 12a3 3 0 0 0 6 0" />
    ) : href === '/settings' ? (
      <>
        <circle cx="12" cy="12" r="3" />
        <path d="M12 2v4m0 12v4M2 12h4m12 0h4M5 5l3 3m8 8 3 3M5 19l3-3m8-8 3-3" />
      </>
    ) : (
      <path d="M3 12h4l3-7 4 14 3-7h4" />
    );
  return (
    <svg
      className="ops-nav-icon"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.7"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      {mark}
    </svg>
  );
}

export function AdminSidebar(): ReactElement {
  const pathname = usePathname() || '/';
  const identity = useAdminIdentity();
  const { open, setOpen } = useAdminNav();
  const deferred = isProductionBuild()
    ? []
    : [...DEFERRED, { href: '/design-system', label: 'Design system' }];

  return (
    <>
      {open ? (
        <button
          type="button"
          className="admin-nav-backdrop"
          aria-label="Close navigation"
          onClick={() => setOpen(false)}
        />
      ) : null}
      <Sidebar
        id="admin-navigation"
        className={`admin-sidebar${open ? ' admin-sidebar--open' : ''}`}
        aria-label="Admin navigation"
      >
        <div className="admin-sidebar__brand">
          <span className="admin-sidebar__logo-swap">
            <BrandLogo
              variant="primary"
              height={26}
              alt="Auvora Admin"
              className="admin-sidebar__logo admin-sidebar__logo--light"
            />
            <BrandLogo
              variant="reverse"
              height={26}
              alt="Auvora Admin"
              className="admin-sidebar__logo admin-sidebar__logo--dark"
            />
          </span>
          <p className="admin-sidebar__brand-label">Operations workspace</p>
        </div>
        {NAV_GROUPS.map((group) => {
          const visible = group.items.filter(
            (item) => !item.permission || hasPermission(identity?.operator, item.permission),
          );
          if (visible.length === 0) return null;
          return (
            <div key={group.label} className="admin-sidebar__group">
              <p className="admin-sidebar__group-label">{group.label}</p>
              <ul className="admin-sidebar__nav">
                {visible.map((item) => {
                  const current = isCurrent(pathname, item.href);
                  return (
                    <li key={item.href}>
                      <Link
                        href={item.href}
                        aria-current={current ? 'page' : undefined}
                        onClick={() => setOpen(false)}
                      >
                        <OpsNavIcon href={item.href} />
                        <span>{item.label}</span>
                      </Link>
                    </li>
                  );
                })}
              </ul>
            </div>
          );
        })}
        {deferred.length > 0 ? (
          <div className="admin-sidebar__group">
            <p className="admin-sidebar__group-label">Lab only</p>
            <ul className="admin-sidebar__nav admin-sidebar__nav--secondary">
              {deferred.map((item) => {
                const current = isCurrent(pathname, item.href);
                return (
                  <li key={item.href}>
                    <Link href={item.href} aria-current={current ? 'page' : undefined}>
                      {item.label}
                    </Link>
                  </li>
                );
              })}
            </ul>
          </div>
        ) : null}
      </Sidebar>
    </>
  );
}

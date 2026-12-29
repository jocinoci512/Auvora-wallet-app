'use client';

import { usePathname, useRouter } from 'next/navigation';
import { useEffect, useState, type ReactElement, type ReactNode } from 'react';
import { Loader } from '@auvora/ui';
import { AdminIdentityProvider } from '../lib/admin-identity';
import { isAdminPublicPath } from '../lib/api-client';
import { canEnterAdminControlPlane } from '../lib/admin-rbac';
import { adminRefresh, adminSession, type AdminOperator } from '../lib/admin-session';

export function AuthGate({ children }: { children: ReactNode }): ReactElement {
  const pathname = usePathname() || '/';
  const router = useRouter();
  const [verifiedPath, setVerifiedPath] = useState<string | null>(null);
  const [identity, setIdentity] = useState<{
    operator: AdminOperator;
    sessionId: string;
    stepUpExp: number | null;
  } | null>(null);

  useEffect(() => {
    if (isAdminPublicPath(pathname)) {
      setVerifiedPath(null);
      setIdentity(null);
      return;
    }
    setVerifiedPath(null);
    let cancelled = false;
    void (async () => {
      try {
        const session = await adminSession();
        if (!cancelled) {
          if (!canEnterAdminControlPlane(session.operator)) {
            router.replace('/forbidden');
            return;
          }
          setIdentity(session);
          setVerifiedPath(pathname);
        }
      } catch (error) {
        const status = (error as { status?: number }).status;
        if (cancelled) return;
        if (status !== 401) {
          router.replace(status === 403 ? '/forbidden' : '/login');
          return;
        }
        try {
          await adminRefresh();
          if (cancelled) return;
          const session = await adminSession();
          if (!cancelled) {
            if (!canEnterAdminControlPlane(session.operator)) {
              router.replace('/forbidden');
              return;
            }
            setIdentity(session);
            setVerifiedPath(pathname);
          }
          return;
        } catch {
          /* fall through */
        }
        if (cancelled) return;
        router.replace('/login');
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [pathname, router]);

  if (verifiedPath !== pathname && !isAdminPublicPath(pathname)) {
    return (
      <div className="admin-auth-loading" role="status">
        <Loader />
        <span>Checking administrator session…</span>
      </div>
    );
  }

  if (!identity) {
    return <>{children}</>;
  }

  return <AdminIdentityProvider value={identity}>{children}</AdminIdentityProvider>;
}

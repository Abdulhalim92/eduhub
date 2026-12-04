/* Кабинеты — только после входа: без токена сервер ничего не отдаст. */
import type { ReactNode } from 'react'
import { Navigate, useLocation } from 'react-router'
import { getToken } from '@/lib/session'

export function RequireSession({ children }: { children: ReactNode }) {
  const location = useLocation()
  if (!getToken()) return <Navigate to={`/login?next=${encodeURIComponent(location.pathname + location.search)}`} replace />
  return children
}

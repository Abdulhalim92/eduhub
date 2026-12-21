/* Разделы — только после входа и только своей роли: ученик не открывает раздел родителя по ссылке (данные всё равно проверяет сервер). */
import type { ReactNode } from 'react'
import { Navigate, useLocation } from 'react-router'
import { getSession, getToken } from '@/lib/session'
import { homeFor } from './navigation'

export function RequireSession({ role, children }: { role?: string; children: ReactNode }) {
  const location = useLocation()
  const session = getSession()
  if (!getToken() || !session) return <Navigate to={`/login?next=${encodeURIComponent(location.pathname + location.search)}`} replace />
  if (role && session.role !== role) return <Navigate to={homeFor(session.role)} replace />
  return children
}

/** Корень сайта: вошедший — в раздел своей роли, остальные — на вход. */
export function RoleHome() {
  const session = getSession()
  if (!getToken() || !session) return <Navigate to="/login" replace />
  return <Navigate to={homeFor(session.role)} replace />
}

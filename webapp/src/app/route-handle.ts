/* Метаданные экрана в `handle` маршрута: заголовок (ключ i18n). */
import { useLocation, useMatches } from 'react-router'
import type { Translation } from '@/i18n/locales/ru'

export type ScreenKey = `screens.${keyof Translation['screens'] & string}`

export type RouteHandle = { title: ScreenKey }

const isRouteHandle = (h: unknown): h is RouteHandle => typeof h === 'object' && h !== null && 'title' in h

/** Метаданные самого глубокого совпавшего маршрута с handle. */
export function useScreen(): RouteHandle | undefined {
  const matches = useMatches()
  for (let i = matches.length - 1; i >= 0; i--) {
    const h = matches[i].handle
    if (isRouteHandle(h)) return h
  }
  return undefined
}

/** Адрес текущего экрана без завершающего «/» — для подсветки пункта меню. */
export function useActivePath(): string {
  const { pathname } = useLocation()
  return pathname.replace(/\/+$/, '') || '/'
}

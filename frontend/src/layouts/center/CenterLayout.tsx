/* Кабинет учебного центра. Прототип: eduhub.html + src/js/core/center-app.js.
   Центр и режим поддержки — в адресе (?center=&support=1, см. CabinetProvider); все ссылки меню их сохраняют. */
import { ArrowLeft, ArrowRight, Building, Lock, Radio } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Link, Navigate, useLocation } from 'react-router'
import { CENTER_NAV } from '@/app/navigation'
import { useActiveNavPath, useScreen } from '@/app/route-handle'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { CabinetProvider } from '@/features/cabinet/CabinetProvider'
import { useLogout } from '@/features/auth/use-logout'
import { assetUrl } from '@/lib/assets'
import { getSession } from '@/lib/session'
import { useRoleLabel } from '@/pages/auth/login/use-role-label'
import { AppShell } from '../shared/AppShell'
import { Header } from '../shared/Header'
import { Sidebar, SidebarLink, SidebarUser } from '../shared/Sidebar'
import { Select } from '@/global/components/Select'

export function CenterLayout() {
  return (
    <CabinetProvider>
      <AppShell
        banner={
          <>
            <SupportBanner />
            <LockedBanner />
          </>
        }
        sidebar={<CenterSidebar />}
        header={<CenterHeader />}
      />
    </CabinetProvider>
  )
}

/** /center → профиль центра с сохранением ?center=&support= (относительный Navigate их бы потерял). */
export function CabinetIndexRedirect() {
  const { search } = useLocation()
  return <Navigate to={{ pathname: 'profile', search }} replace />
}

/** Режим поддержки (PLT-CTR-050): всегда виден, пока SuperAdmin в кабинете центра; выход — в реестр центров. */
function SupportBanner() {
  const { t } = useTranslation()
  const { support, center } = useCabinet()
  if (!support) return null
  return (
    <div role="region" aria-label={t('layout.support.label')} className="z-40 flex shrink-0 flex-wrap items-center justify-between gap-3 border-b border-amber-500/20 bg-slate-900 px-6 py-2 text-white">
      <div className="flex flex-wrap items-center gap-2.5 text-xs">
        <Radio className="size-4 animate-pulse text-orange-500" aria-hidden />
        <span className="font-semibold text-orange-400">{t('layout.support.title')}</span>
        <span className="hidden text-slate-500 sm:inline" aria-hidden>·</span>
        <span className="text-slate-300">{t('layout.support.text', { name: center?.name ?? '…' })}</span>
      </div>
      <Link
        to="/platform/centers"
        className="flex items-center gap-1.5 rounded-lg border border-amber-500/40 bg-amber-600/30 px-3 py-1 text-xs font-medium text-amber-200 transition hover:bg-amber-600/50"
      >
        {t('layout.support.exit')}
        <ArrowRight className="size-3.5" aria-hidden />
      </Link>
    </div>
  )
}

const BALANCE_PATH = '/center/balance'

/** Подписка истекла или центр заблокирован (BR-034, Q-034): сервер открывает кабинет центра только в «Баланс и счета»
   (CenterOwnerSettlementOnly), остальные разделы переводят туда. В режиме поддержки ограничения нет (locked = false). */
function LockedBanner() {
  const { t } = useTranslation()
  const { locked, search } = useCabinet()
  const { pathname } = useLocation()
  if (!locked) return null
  if (pathname !== BALANCE_PATH) return <Navigate to={{ pathname: BALANCE_PATH, search }} replace />
  return (
    <div role="region" aria-label={t('layout.locked.label')} className="z-40 flex shrink-0 flex-wrap items-center justify-between gap-3 border-b border-rose-200 bg-rose-50 px-6 py-2.5 text-rose-900">
      <div className="flex items-center gap-2.5 text-xs">
        <Lock className="size-4 shrink-0 text-rose-600" aria-hidden />
        <span>{t('layout.locked.text')}</span>
      </div>
    </div>
  )
}

function CenterSidebar() {
  const { t } = useTranslation()
  const activePath = useActiveNavPath()
  const { center, search, locked } = useCabinet()
  const nav = locked ? CENTER_NAV.filter(item => item.to === BALANCE_PATH) : CENTER_NAV
  const logout = useLogout()
  const roleLabel = useRoleLabel()
  const session = getSession()
  return (
    <Sidebar
      header={
        <div className="flex items-center gap-3 px-2 py-2">
          {/* без логотипа — значок здания, а не пустой белый квадрат */}
          {center?.logo ? (
            <img src={assetUrl(center.logo)} alt="" className="size-10 shrink-0 rounded-xl bg-white" />
          ) : (
            <span className="flex size-10 shrink-0 items-center justify-center rounded-xl bg-white/10" aria-hidden>
              <Building className="size-5 text-white" />
            </span>
          )}
          <div className="min-w-0 leading-tight">
            <div className="truncate text-sm font-bold text-white">{center?.name ?? t('layout.centerCabinet')}</div>
            {center && <div className="truncate text-[11px] text-sidebar-muted">{t('layout.planOf', { plan: center.plan })}</div>}
          </div>
        </div>
      }
      footer={
        <>
          <Link to="/platform/centers" className="flex items-center gap-2.5 text-xs transition hover:text-white">
            <ArrowLeft className="size-4 text-sidebar-muted" aria-hidden />
            {t('layout.toPlatform')}
          </Link>
          {/* кто вошёл: в режиме поддержки — сотрудник платформы, а не владелец центра */}
          <SidebarUser name={session?.name || center?.owner || ''} role={session ? roleLabel(session.role) : t('layout.roles.centerOwner')} onLogout={logout} />
        </>
      }
    >
      {nav.map(item => (
        <SidebarLink key={item.to} item={item} active={item.to === activePath} search={search} />
      ))}
    </Sidebar>
  )
}

function CenterHeader() {
  const { t } = useTranslation()
  const screen = useScreen()
  const { center, centers, switchCenter, error, retry, search } = useCabinet()
  return (
    <Header
      actions={
        error ? (
          <Button variant="outline" size="sm" onClick={retry}>
            {t('common.retry')}
          </Button>
        ) : centers.length > 0 ? (
          // переключатель центра: список — GET /cabinet/centers; доступ к данным центра проверяет сервер
          <label className="flex min-w-0 items-center gap-3">
            <span className="hidden text-[11px] whitespace-nowrap text-slate-400 md:inline">{t('layout.demoCenter')}</span>
            <Select
              size="sm"
              aria-label={t('layout.centerSwitcher')}
              value={center ? String(center.id) : ''}
              onChange={v => switchCenter(Number(v))}
              className="w-40 bg-slate-50 hover:bg-slate-100 sm:w-64"
            >
              {centers.map(c => (
                <option key={c.id} value={c.id}>
                  {t('layout.centerOption', { name: c.name, city: c.city })}
                </option>
              ))}
            </Select>
          </label>
        ) : null
      }
    >
      {/* цепочка, как в кабинете платформы: крупный заголовок (h1) — в <Page> самого экрана, здесь он не дублируется.
          На телефоне — только текущий экран: начало цепочки не помещается */}
      <nav aria-label={t('layout.breadcrumbs')} className="flex min-w-0 items-center gap-2 text-sm whitespace-nowrap text-slate-500">
        <span className="hidden items-center gap-2 sm:flex">
          {t('layout.centerCabinet')}
          {screen?.parent && (
            <>
              <span className="text-slate-300" aria-hidden>/</span>
              <Link to={screen.parent.to + search} className="transition hover:text-brand">
                {t(screen.parent.title)}
              </Link>
            </>
          )}
          {screen && <span className="text-slate-300" aria-hidden>/</span>}
        </span>
        {screen && (
          <span aria-current="page" className="truncate font-semibold text-slate-900">
            {t(screen.title)}
          </span>
        )}
      </nav>
    </Header>
  )
}

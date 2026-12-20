/* Шапка профиля: баннер, логотип, название и направление, статус и тариф, город, год основания, владелец, телефон, описание. */
import { CalendarDays, MapPin, Phone, UserRound } from 'lucide-react'
import type { ReactNode } from 'react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { StatusBadge } from '@/global/components/StatusBadge'
import type { CenterDto } from '@/features/centers/api/types'
import { CenterStatusBadge } from '@/features/centers/CenterStatusBadge'
import { centerInitials } from '@/features/centers/initials'
import { assetUrl } from '@/lib/assets'
import { formatPhone } from '@/lib/format'
import type { CenterProfileInfo } from '../api/types'

export function Card({ c, p }: { c: CenterDto; p: CenterProfileInfo }) {
  const { t } = useTranslation()
  const banner = assetUrl(p.banner)
  const logo = assetUrl(p.logo)
  return (
    <Panel className="overflow-hidden" aria-labelledby="profile-name">
      <div className="relative h-32 bg-gradient-to-br from-brand-dark via-brand to-brand-light sm:h-44">
        {banner && <img src={banner} alt="" className="h-full w-full object-cover" />}
        <div className="absolute inset-0 bg-gradient-to-t from-heading/50 via-transparent to-transparent" aria-hidden />
      </div>
      <div className="flex flex-col gap-4 px-5 pb-5 sm:px-7 sm:pb-6">
        <div className="relative z-10 -mt-12 flex flex-col gap-4 sm:-mt-14 sm:flex-row sm:items-end sm:justify-between">
          <div className="flex flex-col gap-3 sm:flex-row sm:items-end sm:gap-4">
            <div className="flex size-24 shrink-0 items-center justify-center overflow-hidden rounded-2xl border-4 border-white bg-white shadow-md sm:size-28">
              {logo ? (
                <img src={logo} alt={t('profile.logo', { name: c.name })} className="h-full w-full object-cover" />
              ) : (
                <span className="text-2xl font-extrabold text-brand">{centerInitials(c.name)}</span>
              )}
            </div>
            <div className="min-w-0 pb-1">
              <h2 id="profile-name" className="text-xl leading-tight font-extrabold text-heading sm:text-2xl">
                {c.name}
              </h2>
              <p className="mt-0.5 text-sm text-slate-500">{p.direction || t('profile.noDirection')}</p>
            </div>
          </div>
          <div className="flex flex-wrap items-center gap-2 sm:pb-2">
            <CenterStatusBadge center={c} />
            <StatusBadge tone="indigo">{t('profile.plan.title', { plan: c.plan })}</StatusBadge>
          </div>
        </div>
        {c.status === 'blocked' && (
          <p role="status" className="rounded-xl border border-rose-200 bg-rose-50 px-3 py-2 text-xs text-rose-700">
            {t('profile.blocked')}
          </p>
        )}
        <dl className="flex flex-wrap gap-x-6 gap-y-2 text-[13px]">
          <Meta icon={<MapPin className="size-4" />} label={t('profile.city')} value={c.city} />
          {p.foundedYear ? <Meta icon={<CalendarDays className="size-4" />} label={t('profile.founded')} value={t('profile.foundedValue', { year: p.foundedYear })} /> : null}
          <Meta icon={<UserRound className="size-4" />} label={t('profile.owner')} value={c.owner} />
          {c.phone && (
            <Meta
              icon={<Phone className="size-4" />}
              label={t('profile.phone')}
              value={
                <a href={`tel:${c.phone.replace(/[^\d+]/g, '')}`} className="hover:text-brand hover:underline">
                  {formatPhone(c.phone)}
                </a>
              }
            />
          )}
        </dl>
        {p.description && (
          <div className="border-t border-slate-100 pt-4">
            <p className="max-w-3xl text-[13px] leading-relaxed text-slate-600">{p.description}</p>
          </div>
        )}
      </div>
    </Panel>
  )
}

function Meta({ icon, label, value }: { icon: ReactNode; label: string; value: ReactNode }) {
  return (
    <div className="flex items-center gap-2 text-slate-600">
      <span className="text-slate-400" aria-hidden>
        {icon}
      </span>
      <dt className="sr-only">{label}</dt>
      <dd className="font-medium text-heading">{value}</dd>
    </div>
  )
}

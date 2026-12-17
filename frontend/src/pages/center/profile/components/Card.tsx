/* Карточка центра: баннер, логотип, название, направление, город, год основания, владелец, телефон, описание, статус. */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import type { CenterDto } from '@/features/centers/api/types'
import { CenterStatusBadge } from '@/features/centers/CenterStatusBadge'
import { assetUrl } from '@/lib/assets'
import type { CenterProfileInfo } from '../api/types'
import { formatPhone } from '@/lib/format'

export function Card({ c, p }: { c: CenterDto; p: CenterProfileInfo }) {
  const { t } = useTranslation()
  const banner = assetUrl(p.banner)
  const logo = assetUrl(p.logo)
  return (
    <Panel className="overflow-hidden" aria-labelledby="profile-name">
      <div className="h-28 bg-brand-light sm:h-36">{banner && <img src={banner} alt="" className="h-full w-full object-cover" />}</div>
      <div className="flex flex-col gap-4 p-5">
        <div className="-mt-14 flex flex-wrap items-end justify-between gap-3">
          <div className="flex size-20 items-center justify-center overflow-hidden rounded-2xl border-4 border-white bg-white shadow-sm">
            {logo ? <img src={logo} alt={t('profile.logo', { name: c.name })} className="h-full w-full object-cover" /> : <span className="text-2xl font-extrabold text-brand">{c.name.slice(0, 1)}</span>}
          </div>
          <CenterStatusBadge center={c} />
        </div>
        <div>
          <h2 id="profile-name" className="text-lg font-extrabold text-heading">
            {c.name}
          </h2>
          <p className="text-xs text-slate-500">{p.direction || t('profile.noDirection')}</p>
        </div>
        {c.status === 'blocked' && (
          <p role="status" className="rounded-xl border border-rose-200 bg-rose-50 px-3 py-2 text-xs text-rose-700">
            {t('profile.blocked')}
          </p>
        )}
        <dl className="grid grid-cols-1 gap-x-6 gap-y-2 text-xs sm:grid-cols-2">
          <Row label={t('profile.city')} value={c.city} />
          <Row label={t('profile.founded')} value={p.foundedYear ? String(p.foundedYear) : '—'} />
          <Row label={t('profile.owner')} value={c.owner} />
          <Row label={t('profile.phone')} value={c.phone ? formatPhone(c.phone) : c.phone} />
        </dl>
        {p.description && <p className="text-xs leading-relaxed text-slate-600">{p.description}</p>}
      </div>
    </Panel>
  )
}

function Row({ label, value }: { label: string; value: string }) {
  return (
    <div className="flex justify-between gap-3 border-b border-slate-100 pb-1.5">
      <dt className="text-slate-500">{label}</dt>
      <dd className="text-right font-medium text-heading">{value}</dd>
    </div>
  )
}

/* Курс и цена в месяц, филиал, преподаватель, период обучения. */
import { useTranslation } from 'react-i18next'
import { StatTile } from '@/global/components/StatTile'
import { formatDay, formatMoney } from '@/lib/format'
import type { Group } from '../../api/types'

const year = (iso: string) => new Date(iso).getFullYear()

export function Info({ g }: { g: Group }) {
  const { t } = useTranslation()
  return (
    <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-4">
      <StatTile label={t('groups.page.course')} value={g.course} sub={g.price ? t('groups.page.price', { price: formatMoney(g.price) }) : t('groups.page.noPrice')} valueClassName="text-lg! leading-snug" />
      <StatTile label={t('groups.page.branch')} value={g.branch} sub={`${g.startTime}–${g.endTime}`} valueClassName="text-lg! leading-snug" />
      <StatTile label={t('groups.page.teacher')} value={g.teacher} sub={t('groups.page.duration', { min: g.durationMin })} valueClassName="text-lg! leading-snug" />
      <StatTile
        label={t('groups.page.period')}
        value={`${formatDay(g.startsAt)} — ${formatDay(g.endsAt)}`}
        sub={t('groups.page.year', { from: year(g.startsAt), to: year(g.endsAt) })}
        valueClassName="text-lg! leading-snug"
      />
    </div>
  )
}

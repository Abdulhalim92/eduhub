/* Плитки дня: уроки сегодня, ученики в группах дня, начислено за месяц (ведёт в «Доход»). */
import type { ReactNode } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Panel } from '@/global/components/Panel'
import { formatMoney } from '@/lib/format'

type Props = { lessons: number; conducted: number; students: number; month: string; accrued?: number; accruedError: boolean }

export function DayTiles({ lessons, conducted, students, month, accrued, accruedError }: Props) {
  const { t } = useTranslation()
  return (
    <div className="grid grid-cols-2 gap-3 sm:grid-cols-3">
      <Tile label={t('teacher.day.lessonsToday')} value={String(lessons)} sub={t('teacher.day.conducted', { count: conducted })} />
      <Tile label={t('teacher.day.studentsToday')} value={String(students)} sub={t('teacher.day.studentsSub')} />
      <Link to="/teacher/income" className="col-span-2 rounded-2xl focus-visible:ring-3 focus-visible:ring-ring/50 focus-visible:outline-none sm:col-span-1">
        <Tile
          label={t('teacher.day.accrued', { month })}
          value={accrued === undefined ? (accruedError ? '—' : '') : formatMoney(accrued)}
          sub={t('teacher.day.accruedSub')}
          loading={accrued === undefined && !accruedError}
        />
      </Link>
    </div>
  )
}

function Tile({ label, value, sub, loading }: { label: string; value: string; sub: string; loading?: boolean }): ReactNode {
  return (
    <Panel className="h-full p-4 transition hover:border-brand/40">
      <div className="text-xs font-medium text-slate-500">{label}</div>
      {loading ? (
        <div className="mt-2 h-7 animate-pulse rounded-lg bg-slate-100" aria-busy />
      ) : (
        <div className="mt-2 text-lg leading-tight font-extrabold text-heading tabular-nums sm:text-2xl">{value}</div>
      )}
      <div className="mt-1.5 text-[11px] text-slate-500 sm:text-xs">{sub}</div>
    </Panel>
  )
}

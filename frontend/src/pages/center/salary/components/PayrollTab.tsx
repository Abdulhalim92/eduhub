/* Раздел «К выплате» (CTR-PAY-030): ведомость за месяц по преподавателям, отметка выплаты и ручные записи (аванс, штраф, премия).
   Итог выплаты попадает в зарплатные расходы отчёта о прибыли (CTR-FIN-080). */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { StatTile } from '@/global/components/StatTile'
import { formatMoney } from '@/lib/format'
import { periodLabel } from '@/lib/period'
import { useGetAccrualsQuery, useGetEntriesQuery, useGetPayoutsQuery } from '../api/salaryApi'
import { EntriesList } from './EntriesList'
import { PayoutConfirm } from './PayoutConfirm'
import { PayrollList } from './PayrollList'
import { buildPayroll, type PayrollRow } from './payroll'

type Props = {
  centerId: number
  period: string
  /** Первый и последний день месяца — для начислений. */
  range: { from: string; to: string }
  teacherId?: number
  teacher: (id: number) => string
  writable: boolean
  emptyReset?: () => void
}

export function PayrollTab({ centerId, period, range, teacherId, teacher, writable, emptyReset }: Props) {
  const { t } = useTranslation()
  const accruals = useGetAccrualsQuery({ centerId, teacherId, ...range })
  const entries = useGetEntriesQuery({ centerId, period, teacherId })
  const payouts = useGetPayoutsQuery({ centerId, period, teacherId })
  const [paying, setPaying] = useState<PayrollRow | null>(null)

  const loaded = accruals.data && entries.data && payouts.data
  const error = accruals.error ?? entries.error ?? payouts.error
  const retry = () => {
    accruals.refetch()
    entries.refetch()
    payouts.refetch()
  }
  // по имени преподавателя, при равных именах — по id: порядок строк не прыгает между страницами
  const rows = loaded
    ? buildPayroll(accruals.data!, entries.data!, payouts.data!).sort((a, b) => teacher(a.teacherId).localeCompare(teacher(b.teacherId), 'ru') || a.teacherId - b.teacherId)
    : undefined
  const toPay = (rows ?? []).filter(r => !r.payout && r.net > 0).reduce((sum, r) => sum + r.net, 0)
  const paid = (payouts.data ?? []).reduce((sum, p) => sum + p.amount, 0)

  return (
    <>
      <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-3">
        <StatTile label={t('salary.payroll.toPay')} value={formatMoney(toPay)} sub={periodLabel(period)} />
        <StatTile label={t('salary.payroll.paidTotal')} value={formatMoney(paid)} sub={t('salary.payroll.paidCount', { count: payouts.data?.length ?? 0 })} />
        <StatTile label={t('salary.payroll.entriesCount')} value={String(entries.data?.length ?? 0)} sub={t('salary.payroll.entriesSub')} />
      </div>
      <Panel className="overflow-hidden">
        <PayrollList rows={rows} error={error} onRetry={retry} teacher={teacher} writable={writable} onPay={setPaying} emptyReset={emptyReset} />
      </Panel>
      <p className="text-[11px] text-slate-500">{t('salary.payroll.note')}</p>
      <section className="flex flex-col gap-3" aria-labelledby="salary-entries-title">
        <h2 id="salary-entries-title" className="text-sm font-bold text-heading">
          {t('salary.entries.title')}
        </h2>
        <Panel className="overflow-hidden">
          <EntriesList items={entries.data} error={entries.error} onRetry={entries.refetch} teacher={teacher} emptyReset={emptyReset} />
        </Panel>
      </section>
      <PayoutConfirm row={paying} centerId={centerId} period={period} teacher={teacher} onClose={() => setPaying(null)} />
    </>
  )
}

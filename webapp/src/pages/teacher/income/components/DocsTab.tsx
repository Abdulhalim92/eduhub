/* Вкладка «Справки»: справка о доходе за выбранные месяцы (данные с сервера) и справка о выплатах в PDF.
   Период — до 24 последних месяцев; «с» не позже «по» (проверка для удобства, сервер проверяет сам). */
import { Download } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { Field } from '@/global/components/Field'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { Select } from '@/global/components/Select'
import { StatusBadge } from '@/global/components/StatusBadge'
import { ListEmpty } from '@/global/components/list-states'
import { useDates } from '@/lib/dates'
import { formatMoney } from '@/lib/format'
import { PAGE_SIZE } from '@/lib/pager'
import { useDownloadStatementMutation, useIncomeCertificateQuery } from '../../api/teacherApi'
import { lastMonths, periodDays, shiftPeriod } from '../../lib/income'
import { MONTH_TONE } from './monthStatus'

export function DocsTab({ current }: { current: string }) {
  const { t } = useTranslation()
  const dates = useDates()
  const options = lastMonths(current, 24).reverse()
  const [from, setFrom] = useState(() => shiftPeriod(current, -5))
  const [to, setTo] = useState(current)
  const [page, setPage] = useState(1)
  const pick = (set: (v: string) => void) => (v: string) => {
    set(v)
    setPage(1)
  }
  const valid = from <= to
  const cert = useIncomeCertificateQuery({ from, to }, { skip: !valid })
  const [download, { isLoading }] = useDownloadStatementMutation()
  const data = cert.currentData
  const months = [...(data?.months ?? [])].sort((a, b) => b.period.localeCompare(a.period))

  const pdf = async () => {
    try {
      await download(periodDays(from, to)).unwrap()
    } catch (e) {
      toast.error(errorMessage(e, t('teacher.income.docs.pdfError')))
    }
  }

  const monthSelect = (id: string, value: string, onChange: (v: string) => void) => (
    <Select id={id} value={value} onChange={onChange} size="md">
      {options.map(p => (
        <option key={p} value={p}>
          {dates.period(p)}
        </option>
      ))}
    </Select>
  )

  return (
    <div className="flex flex-col gap-4">
      <Panel className="p-4 sm:p-5">
        <h2 className="text-sm font-bold text-heading">{t('teacher.income.docs.title')}</h2>
        <p className="mt-0.5 text-[11px] text-slate-500">{t('teacher.income.docs.text')}</p>
        <div className="mt-3 grid grid-cols-2 gap-3">
          <Field label={t('teacher.income.docs.from')} htmlFor="cert-from">
            {monthSelect('cert-from', from, pick(setFrom))}
          </Field>
          <Field label={t('teacher.income.docs.to')} htmlFor="cert-to" error={valid ? undefined : t('teacher.income.docs.badRange')}>
            {monthSelect('cert-to', to, pick(setTo))}
          </Field>
        </div>
        <Button size="lg" className="mt-4 w-full sm:w-auto" onClick={pdf} disabled={!valid || isLoading}>
          <Download className="size-4" aria-hidden />
          {isLoading ? t('teacher.income.docs.pdfLoading') : t('teacher.income.docs.pdf')}
        </Button>
      </Panel>

      {valid && (
        <Panel className="overflow-hidden">
          {cert.error && !data ? (
            <QueryError error={cert.error} onRetry={() => cert.refetch()} />
          ) : !data ? (
            <div className="m-4 h-40 animate-pulse rounded-xl bg-slate-100" aria-busy />
          ) : (
            <>
              <div className="p-4 sm:p-5">
                <h3 className="text-sm font-bold text-heading">{t('teacher.income.docs.certificate')}</h3>
                <p className="mt-0.5 text-[11px] text-slate-500">
                  {data.teacherName} · {data.centerName}
                </p>
                <dl className="mt-3 grid grid-cols-2 gap-3">
                  <div className="rounded-xl bg-slate-50 p-3">
                    <dt className="text-[11px] text-slate-500">{t('teacher.income.docs.accrued')}</dt>
                    <dd className="text-sm font-extrabold whitespace-nowrap text-heading tabular-nums sm:text-base">{formatMoney(data.totalAccrued)}</dd>
                  </div>
                  <div className="rounded-xl bg-slate-50 p-3">
                    <dt className="text-[11px] text-slate-500">{t('teacher.income.docs.paid')}</dt>
                    <dd className="text-sm font-extrabold whitespace-nowrap text-emerald-700 tabular-nums sm:text-base">{formatMoney(data.totalPaid)}</dd>
                  </div>
                </dl>
              </div>
              {months.length === 0 ? (
                <ListEmpty text={t('teacher.income.docs.empty')} />
              ) : (
                <>
                <ul className="divide-y divide-slate-100 border-t border-slate-100">
                  {months.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE).map(m => (
                    <li key={m.period} className="flex items-center gap-3 px-4 py-3 sm:px-5">
                      <div className="min-w-0 flex-1">
                        <div className="text-sm font-semibold text-heading first-letter:uppercase">{dates.period(m.period)}</div>
                        <div className="mt-0.5 text-[11px] text-slate-500">{t('teacher.income.paidOf', { paid: formatMoney(m.paid), net: formatMoney(m.net) })}</div>
                      </div>
                      <StatusBadge tone={MONTH_TONE[m.status]}>{t(`teacher.income.status.${m.status}`)}</StatusBadge>
                    </li>
                  ))}
                </ul>
                <Pager page={page} total={months.length} onPage={setPage} />
                </>
              )}
              <p className="border-t border-slate-100 px-4 py-3 text-[11px] text-slate-500 sm:px-5">{t('teacher.income.docs.issued', { date: dates.dateTime(data.issuedAt) })}</p>
            </>
          )}
        </Panel>
      )}
    </div>
  )
}

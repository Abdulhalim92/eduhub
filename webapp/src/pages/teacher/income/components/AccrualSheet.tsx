/* Расчётный лист начисления: группа, курс, филиал, дата занятия, замена, дата начисления, схема оплаты, расчёт (detail с сервера — как сумма получена) и сумма; занятие — ссылкой
   на журнал. Сумма не пересчитывается на клиенте. */
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Button } from '@/components/ui/button'
import { DialogFooter } from '@/components/ui/dialog'
import { FormDialog } from '@/global/components/FormDialog'
import { parseDay, useDates } from '@/lib/dates'
import { formatMoney } from '@/lib/format'
import type { SalaryAccrual } from '../../api/types'

export function AccrualSheet({ accrual: a, onClose }: { accrual: SalaryAccrual; onClose: () => void }) {
  const { t } = useTranslation()
  const dates = useDates()
  const rows: [string, string][] = [
    ...(a.groupName ? ([[t('teacher.income.sheet.group'), a.groupName]] as [string, string][]) : []),
    ...(a.course ? ([[t('teacher.income.sheet.course'), a.course]] as [string, string][]) : []),
    ...(a.branch ? ([[t('teacher.income.sheet.branch'), a.branch]] as [string, string][]) : []),
    ...(a.lessonDate ? ([[t('teacher.income.sheet.lessonDate'), dates.dayMonth(parseDay(a.lessonDate))]] as [string, string][]) : []),
    ...(a.substitution ? ([[t('teacher.income.substitution'), '✓']] as [string, string][]) : []),
    [t('teacher.income.sheet.date'), dates.date(a.at)],
    [t('teacher.income.sheet.scheme'), t(`teacher.income.schemes.${a.schemeType}`, { defaultValue: a.schemeType })],
    [t('teacher.income.sheet.detail'), a.detail || '—'],
  ]
  return (
    <FormDialog open busy={false} onClose={onClose} title={t('teacher.income.sheet.title')}>
      <dl className="flex flex-col divide-y divide-slate-100 text-sm">
        {rows.map(([k, v]) => (
          <div key={k} className="flex justify-between gap-4 py-2.5">
            <dt className="text-slate-500">{k}</dt>
            <dd className="text-right font-medium text-heading">{v}</dd>
          </div>
        ))}
        <div className="flex justify-between gap-4 py-3">
          <dt className="font-semibold text-heading">{t('teacher.income.sheet.amount')}</dt>
          <dd className="text-lg font-extrabold text-heading tabular-nums">{formatMoney(a.amount)}</dd>
        </div>
      </dl>
      <DialogFooter>
        {a.lessonId && (
          <Button variant="outline" size="lg" asChild>
            <Link to={`/teacher/lessons/${a.lessonId}`}>{t('teacher.income.sheet.lesson')}</Link>
          </Button>
        )}
        <Button size="lg" onClick={onClose}>
          {t('common.close')}
        </Button>
      </DialogFooter>
    </FormDialog>
  )
}

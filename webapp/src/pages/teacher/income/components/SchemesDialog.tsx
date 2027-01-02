/* «Схема выплат» (CTR-PAY-010): свои схемы в центре только для просмотра — по умолчанию и по группам. */
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { DialogFooter } from '@/components/ui/dialog'
import { FormDialog } from '@/global/components/FormDialog'
import { ListSkeleton } from '@/global/components/list-states'
import { QueryError } from '@/global/components/QueryError'
import { formatMoney } from '@/lib/format'
import { useSalarySchemesQuery } from '../../api/teacherApi'
import type { TeacherScheme } from '../../api/types'

export function SchemesDialog({ onClose }: { onClose: () => void }) {
  const { t } = useTranslation()
  const q = useSalarySchemesQuery()
  const rule = (s: TeacherScheme) =>
    s.type === 'revshare'
      ? t('teacher.income.scheme.revshare', { percent: s.percent, price: formatMoney(s.lessonPrice) })
      : t(`teacher.income.scheme.${s.type}`, { amount: formatMoney(s.rate) })
  return (
    <FormDialog open busy={false} onClose={onClose} title={t('teacher.income.scheme.title')} text={t('teacher.income.scheme.text')}>
      {q.error && !q.currentData ? (
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      ) : !q.currentData ? (
        <ListSkeleton />
      ) : q.currentData.length === 0 ? (
        <p className="py-4 text-center text-sm text-slate-500">{t('teacher.income.scheme.empty')}</p>
      ) : (
        <ul className="flex flex-col divide-y divide-slate-100 rounded-xl border border-slate-200">
          {q.currentData.map(s => (
            <li key={s.id} className="px-4 py-3">
              <div className="text-sm font-semibold text-heading">
                {s.groupId === null ? t('teacher.income.scheme.default') : t('teacher.income.scheme.group', { name: s.groupName })}
              </div>
              <div className="mt-0.5 text-xs text-slate-500">{t(`teacher.income.schemes.${s.type}`)}</div>
              <div className="mt-1 text-sm text-slate-700 tabular-nums">{rule(s)}</div>
            </li>
          ))}
        </ul>
      )}
      <DialogFooter>
        <Button size="lg" onClick={onClose}>
          {t('common.close')}
        </Button>
      </DialogFooter>
    </FormDialog>
  )
}

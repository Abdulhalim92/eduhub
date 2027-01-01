/* Карточка задания: условие, срок, режим, статус, результат и комментарий преподавателя. children — блок сдачи
   (только у ученика); у родителя карточка только для просмотра, без текста и файлов работы ребёнка. */
import type { ReactNode } from 'react'
import { useTranslation } from 'react-i18next'
import { FormDialog } from '@/global/components/FormDialog'
import { StatusBadge } from '@/global/components/StatusBadge'
import { useDates } from '@/lib/dates'
import { STATUS_TONE } from './lib'
import { ResultText } from './ResultText'
import type { LearnerHomework } from './types'

export function HomeworkCard({ h, onClose, busy = false, children }: { h: LearnerHomework; onClose: () => void; busy?: boolean; children?: ReactNode }) {
  const { t } = useTranslation()
  const dates = useDates()
  const status = h.my?.status ?? 'not_submitted'
  return (
    <FormDialog open busy={busy} onClose={onClose} title={h.title}>
      <div className="flex flex-col gap-4">
        <div className="flex flex-wrap items-center gap-2 text-[11px] text-slate-500">
          <StatusBadge tone={STATUS_TONE[status]}>{t(`homework.status.${status}`)}</StatusBadge>
          <span>{t(`homework.mode.${h.mode}`)}</span>
          {h.deadline && <span>{t('homework.until', { date: dates.dateTime(h.deadline) })}</span>}
          {h.mode === 'online' && !h.acceptLate && <span>{t('homework.noLate')}</span>}
        </div>
        {h.body && <p className="text-sm whitespace-pre-line text-heading">{h.body}</p>}
        {h.mode === 'teacher_mark' && status === 'not_submitted' && <p className="rounded-xl bg-slate-50 px-3 py-2 text-xs text-slate-600">{t('homework.inClass')}</p>}
        {h.my?.submittedAt && <p className="text-[11px] text-slate-500">{t('homework.submittedAt', { date: dates.dateTime(h.my.submittedAt) })}</p>}
        {(h.my?.reviewedAt || h.my?.comment) && (
          <div className="rounded-xl border border-emerald-100 bg-emerald-50/60 px-3 py-2">
            <div className="flex items-center justify-between gap-2">
              <span className="text-[11px] font-semibold text-emerald-800">{t('homework.result')}</span>
              <ResultText h={h} className="text-sm font-bold text-heading" />
            </div>
            {h.my?.comment && <p className="mt-1 text-sm whitespace-pre-line text-heading">{h.my.comment}</p>}
          </div>
        )}
        {children}
      </div>
    </FormDialog>
  )
}

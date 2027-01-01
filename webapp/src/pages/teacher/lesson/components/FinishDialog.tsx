/* Подтверждение «Закончить урок»: итог посещаемости, предупреждения (несохранённые отметки, нет темы). */
import { useTranslation } from 'react-i18next'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import type { AttendanceEntry } from '../../api/types'
import { attendanceCounts } from '../../lib/journal'

type Props = { entries: AttendanceEntry[]; unsaved: number; hasTopic: boolean; busy: boolean; onClose: () => void; onConfirm: () => void }

export function FinishDialog({ entries, unsaved, hasTopic, busy, onClose, onConfirm }: Props) {
  const { t } = useTranslation()
  const c = attendanceCounts(entries)
  return (
    <FormDialog open busy={busy} onClose={onClose} title={t('teacher.lesson.finishTitle')} text={t('teacher.lesson.finishText')}>
      <form
        className="flex flex-col gap-4"
        onSubmit={e => {
          e.preventDefault()
          onConfirm()
        }}
      >
        <p className="rounded-xl bg-slate-50 px-3 py-2 text-xs font-semibold text-heading">{t('teacher.lesson.counts', c)}</p>
        {unsaved > 0 && <p className="text-xs text-amber-700">{t('teacher.lesson.finishUnsaved', { count: unsaved })}</p>}
        {!hasTopic && <p className="text-xs text-slate-500">{t('teacher.lesson.finishNoTopic')}</p>}
        <FormFooter busy={busy} onCancel={onClose} submit={t('teacher.lesson.finishConfirm')} busyLabel={t('teacher.lesson.finishing')} />
      </form>
    </FormDialog>
  )
}

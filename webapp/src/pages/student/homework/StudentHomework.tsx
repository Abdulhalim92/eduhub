/* ДЗ ученика (вкладка «Учёбы»): список и карточка задания со сдачей и файлами своей сдачи. */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { HomeworkCard } from '@/pages/learner/homework/HomeworkCard'
import { HomeworkList } from '@/pages/learner/homework/HomeworkList'
import { canSubmit, isOverdue } from '@/pages/learner/homework/lib'
import type { LearnerHomework } from '@/pages/learner/homework/types'
import { useMyHomeworksQuery } from '../api/studentApi'
import { MyFiles } from './MyFiles'
import { SubmitForm } from './SubmitForm'

export function StudentHomework() {
  const { t } = useTranslation()
  const [open, setOpen] = useState<LearnerHomework | null>(null)
  const [busy, setBusy] = useState(false)
  const [now] = useState(() => new Date())

  return (
    <>
      <HomeworkList useList={useMyHomeworksQuery} onOpen={setOpen} emptyText={t('homework.empty')} />
      {open && (
        <HomeworkCard h={open} busy={busy} onClose={() => setOpen(null)}>
          {canSubmit(open, now) ? (
            <SubmitForm key={open.id} h={open} onBusy={setBusy} onDone={() => setOpen(null)} />
          ) : (
            <>
              <MyFiles hid={open.id} files={open.my?.files ?? []} />
              {open.mode === 'online' && open.my?.status === 'not_submitted' && isOverdue(open, now) && (
                <p className="rounded-xl bg-rose-50 px-3 py-2 text-xs text-rose-700">{t('homework.closed')}</p>
              )}
            </>
          )}
        </HomeworkCard>
      )}
    </>
  )
}

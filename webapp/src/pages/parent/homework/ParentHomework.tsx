/* ДЗ ребёнка для родителя (вкладка «Расписания»): задания, статус сдачи, оценка и комментарий преподавателя.
   Текст и файлы работы ребёнка родителю не показываются; сдаёт работу только ученик. */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { HomeworkCard } from '@/pages/learner/homework/HomeworkCard'
import { HomeworkList } from '@/pages/learner/homework/HomeworkList'
import type { HomeworkListArgs, LearnerHomework } from '@/pages/learner/homework/types'
import { useChildHomeworksQuery } from '../api/parentApi'
import { useCurrentChild } from '../lib/child'

export function ParentHomework() {
  const { t } = useTranslation()
  const child = useCurrentChild()
  const [open, setOpen] = useState<LearnerHomework | null>(null)
  const useList = (args: HomeworkListArgs) => useChildHomeworksQuery({ sid: child.studentId, ...args })
  return (
    <>
      <HomeworkList key={child.studentId} useList={useList} onOpen={setOpen} emptyText={t('homework.emptyChild')} />
      {open && (
        <HomeworkCard h={open} onClose={() => setOpen(null)}>
          <p className="text-[11px] text-slate-500">{t('homework.parentHint')}</p>
        </HomeworkCard>
      )}
    </>
  )
}

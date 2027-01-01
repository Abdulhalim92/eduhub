/* Состав группы: только имя и статус. Телефоны, долги и фото детей преподавателю не показываются (BR-050). */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { Person } from '@/global/components/Person'
import { StatusBadge } from '@/global/components/StatusBadge'
import { ListEmpty } from '@/global/components/list-states'
import { PAGE_SIZE } from '@/lib/pager'
import type { TeacherGroupDetail } from '../../api/types'

export function RosterTab({ students }: { students: TeacherGroupDetail['students'] }) {
  const { t } = useTranslation()
  const [page, setPage] = useState(1)
  if (students.length === 0)
    return (
      <Panel>
        <ListEmpty text={t('teacher.lesson.rosterEmpty')} />
      </Panel>
    )
  return (
    <Panel className="overflow-hidden">
      <ul className="divide-y divide-slate-100">
        {students.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE).map(s => (
          <li key={s.id} className="flex items-center justify-between gap-3 px-4 py-3 text-xs sm:px-5">
            <Person name={s.name} />
            {s.status !== 'active' && <StatusBadge tone="slate">{t('teacher.groups.blocked')}</StatusBadge>}
          </li>
        ))}
      </ul>
      <Pager page={page} total={students.length} onPage={setPage} />
    </Panel>
  )
}

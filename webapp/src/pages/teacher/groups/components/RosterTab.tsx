/* Состав группы: имя, статус и показатели по журналу группы — посещаемость, средняя оценка, баллы группы (BR-062).
   Строка открывает карточку ученика. Телефоны, долги и фото детей преподавателю не показываются (BR-050). */
import { ChevronRight } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { Person } from '@/global/components/Person'
import { StatusBadge } from '@/global/components/StatusBadge'
import { ListEmpty } from '@/global/components/list-states'
import { PAGE_SIZE } from '@/lib/pager'
import type { RosterStudent } from '../../api/types'
import { statsLine } from './studentStats'

export function RosterTab({ groupId, students }: { groupId: number; students: RosterStudent[] }) {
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
          <li key={s.id}>
            <Link to={`/teacher/groups/${groupId}/students/${s.id}`} className="flex items-center gap-3 px-4 py-3 text-xs transition hover:bg-slate-50 sm:px-5">
              <div className="min-w-0 flex-1">
                <Person name={s.name} />
                <p className="mt-1 pl-11 text-[11px] text-slate-500">{statsLine(t, s)}</p>
              </div>
              {s.status !== 'active' && <StatusBadge tone="slate">{t('teacher.groups.blocked')}</StatusBadge>}
              <ChevronRight className="size-4 shrink-0 text-slate-400" aria-hidden />
            </Link>
          </li>
        ))}
      </ul>
      <Pager page={page} total={students.length} onPage={setPage} />
    </Panel>
  )
}

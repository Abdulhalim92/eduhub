/* Профиль преподавателя (по образцу teacher_profile_* мобильного приложения): плитки «Группы / Ученики / Оценка родителей»
   и «Где я работаю» — активный центр с филиалами его групп и другие центры, где есть роль преподавателя (переключение —
   в разделе ролей выше). Группы и оценки — из тех же запросов, что кабинет (GET /me/teacher/groups, /me/teacher/ratings). */
import { Building2, Star, Users, UsersRound } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { useTeacherGroupsQuery, useTeacherRatingsQuery } from '@/pages/teacher/api/teacherApi'

type Props = { centerName: string; otherCenters: string[] }

export function TeacherWork({ centerName, otherCenters }: Props) {
  const { t, i18n } = useTranslation()
  const groups = useTeacherGroupsQuery()
  const ratings = useTeacherRatingsQuery()
  const list = groups.data ?? []
  const students = list.reduce((s, g) => s + g.members, 0)
  const branches = [...new Set(list.map(g => g.branch).filter(Boolean))].sort((a, b) => a.localeCompare(b))
  const avg = ratings.data?.lessons.avg ?? null
  const tiles = [
    { icon: UsersRound, label: t('profile.teacher.groups'), value: groups.data ? String(list.length) : '…' },
    { icon: Users, label: t('profile.teacher.students'), value: groups.data ? String(students) : '…' },
    { icon: Star, label: t('profile.teacher.rating'), value: !ratings.data ? '…' : avg === null ? '—' : avg.toLocaleString(i18n.language, { maximumFractionDigits: 1 }) },
  ]

  return (
    <>
      <div className="grid grid-cols-3 gap-2">
        {tiles.map(({ icon: Icon, label, value }) => (
          <Panel key={label} className="flex flex-col items-center gap-1 px-2 py-3 text-center">
            <Icon className="size-5 text-brand" aria-hidden />
            <span className="text-lg font-extrabold text-heading tabular-nums">{value}</span>
            <span className="text-[11px] leading-tight text-slate-500">{label}</span>
          </Panel>
        ))}
      </div>
      <Panel className="p-5">
        <h2 className="text-sm font-bold text-heading">{t('profile.teacher.where')}</h2>
        <ul className="mt-3 flex flex-col gap-3">
          <li className="flex gap-3">
            <Building2 className="mt-0.5 size-4 shrink-0 text-brand" aria-hidden />
            <div className="min-w-0 text-sm">
              <div className="font-semibold text-heading">{centerName}</div>
              <div className="text-xs text-slate-500">{branches.length ? t('profile.teacher.branches', { list: branches.join(', ') }) : t('profile.teacher.noBranches')}</div>
            </div>
          </li>
          {otherCenters.map(c => (
            <li key={c} className="flex gap-3">
              <Building2 className="mt-0.5 size-4 shrink-0 text-slate-400" aria-hidden />
              <div className="min-w-0 text-sm">
                <div className="font-semibold text-heading">{c}</div>
                <div className="text-xs text-slate-500">{t('profile.teacher.switchHint')}</div>
              </div>
            </li>
          ))}
        </ul>
      </Panel>
    </>
  )
}

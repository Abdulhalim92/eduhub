/* Раздел преподавателя: на сервере пока нет роли teacher и API преподавателя (журнал, группы, материалы, зарплата),
   поэтому экраны переносятся после серверной части (NFR-CLI-020, этап 2). */
import { GraduationCap } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'

export function TeacherSoon() {
  const { t } = useTranslation()
  return (
    <Panel className="flex flex-col items-center gap-3 px-6 py-12 text-center">
      <span className="flex size-12 items-center justify-center rounded-2xl bg-brand-subtle text-brand" aria-hidden>
        <GraduationCap className="size-6" />
      </span>
      <h2 className="text-base font-bold text-heading">{t('teacher.title')}</h2>
      <p className="max-w-md text-sm text-slate-500">{t('teacher.text')}</p>
    </Panel>
  )
}

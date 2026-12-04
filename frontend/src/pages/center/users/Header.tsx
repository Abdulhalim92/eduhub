/* Кнопка «Добавить ученика»; у заблокированного центра — пояснение (BR-012). Сотрудники добавляются в разделе «Сотрудники» (BR-023). */
import { Plus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { AddStudentDialog } from './components/AddStudentDialog'
import { useUsers, type UsersFilters } from './use-users-filters'

export function Header({ filters }: { filters: UsersFilters }) {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const groups = useUsers(filters).data?.groups ?? []
  const [open, setOpen] = useState(false)
  if (!center) return null
  if (center.status !== 'active') return <p className="max-w-xs rounded-xl border border-amber-200 bg-amber-50 px-3 py-2 text-[11px] text-amber-800">{t('users.blockedNote')}</p>
  return (
    <>
      <Button size="lg" onClick={() => setOpen(true)}>
        <Plus aria-hidden />
        {t('users.add')}
      </Button>
      <AddStudentDialog open={open} centerId={center.id} groups={groups} onClose={() => setOpen(false)} />
    </>
  )
}

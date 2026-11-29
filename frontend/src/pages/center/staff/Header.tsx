/* «Добавить сотрудника» — только если сервер разрешил (meta.canAdd); иначе пояснение: центр заблокирован (BR-012) или лимит исчерпан (BR-023). */
import { Plus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { AddStaffDialog } from './components/AddStaffDialog'
import { useStaff, type StaffFilters } from './use-staff-filters'

export function Header({ filters }: { filters: StaffFilters }) {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const data = useStaff(filters).data
  const [open, setOpen] = useState(false)
  if (!center || !data) return null
  return (
    <>
      {data.meta.canAdd ? (
        <Button size="lg" onClick={() => setOpen(true)}>
          <Plus aria-hidden />
          {t('staff.add')}
        </Button>
      ) : (
        <p className="max-w-xs rounded-xl border border-amber-200 bg-amber-50 px-3 py-2 text-[11px] text-amber-800">
          {center.status !== 'active' ? t('staff.blockedNote') : t('staff.limitNote')}
        </p>
      )}
      {/* окно не зависит от кнопки: после добавления последнего места кнопка исчезает, а пароль ещё должен быть виден */}
      <AddStaffDialog open={open} centerId={center.id} roles={data.roles} onClose={() => setOpen(false)} />
    </>
  )
}

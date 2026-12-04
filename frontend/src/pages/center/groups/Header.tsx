/* «Добавить группу»; у заблокированного центра — пояснение (BR-012). */
import { Plus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { GroupFormDialog } from './components/GroupFormDialog'
import { useGroups, type GroupsFilters } from './use-groups-filters'

export function Header({ filters }: { filters: GroupsFilters }) {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const options = useGroups(filters).data?.options
  const [open, setOpen] = useState(false)
  if (!center || !options) return null
  if (center.status !== 'active') return <p className="max-w-xs rounded-xl border border-amber-200 bg-amber-50 px-3 py-2 text-[11px] text-amber-800">{t('groups.blockedNote')}</p>
  return (
    <>
      <Button size="lg" onClick={() => setOpen(true)}>
        <Plus aria-hidden />
        {t('groups.add')}
      </Button>
      <GroupFormDialog open={open} centerId={center.id} options={options} onClose={() => setOpen(false)} />
    </>
  )
}

/* Действие страницы группы: «Изменить группу» (у действующего центра). */
import { SlidersHorizontal } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import type { GroupDetail } from '../api/types'
import { GroupFormDialog } from '../components/GroupFormDialog'

export function Header({ data }: { data: GroupDetail }) {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const [open, setOpen] = useState(false)
  if (!center || center.status !== 'active') return null
  return (
    <>
      <Button variant="outline" size="lg" onClick={() => setOpen(true)}>
        <SlidersHorizontal aria-hidden />
        {t('groups.page.edit')}
      </Button>
      <GroupFormDialog open={open} centerId={center.id} options={data.options} group={data.group} onClose={() => setOpen(false)} />
    </>
  )
}

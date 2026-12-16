/* Состав группы: ФИО, телефон, дата вступления, статус. Добавить и убрать можно у действующей группы действующего центра;
   убранный ученик остаётся в центре без группы (CTR-GRP-010, критерий 3). */
import { Plus, UserMinus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Panel } from '@/global/components/Panel'
import { Person } from '@/global/components/Person'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import {
  AlertDialog,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
} from '@/components/ui/alert-dialog'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { formatDay, formatPhone } from '@/lib/format'
import { UserStatusBadge } from '@/features/cabinet/UserStatusBadge'
import { useRemoveGroupStudentMutation } from '../../api/groupsApi'
import type { GroupDetail, GroupStudent } from '../../api/types'
import { AddToGroupDialog } from './AddToGroupDialog'

export function Students({ data }: { data: GroupDetail }) {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const g = data.group
  const editable = center?.status === 'active' && g.status === 'active'
  const [adding, setAdding] = useState(false)
  const [removing, setRemoving] = useState<GroupStudent | null>(null)
  const [remove, { isLoading }] = useRemoveGroupStudentMutation()

  const columns: Column<GroupStudent>[] = [
    { key: 'name', header: t('users.columns.name'), card: 'title', cell: s => <Person name={s.name} /> },
    { key: 'phone', header: t('users.columns.phone'), className: 'tabular-nums text-slate-600', cell: s => formatPhone(s.phone) },
    { key: 'joined', header: t('groups.page.joined'), className: 'text-slate-500', cell: s => formatDay(s.joinedAt) },
    { key: 'status', header: t('users.columns.status'), cell: s => <UserStatusBadge status={s.status} /> },
  ]

  const confirm = async () => {
    if (!removing || !center) return
    try {
      await remove({ centerId: center.id, id: g.id, studentId: removing.id }).unwrap()
      toast.success(t('groups.page.removed', { name: removing.name }))
      setRemoving(null)
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  return (
    <Panel className="flex flex-col overflow-hidden" aria-labelledby="students-title">
      <div className="flex flex-wrap items-center justify-between gap-3 border-b border-slate-100 px-4 py-4 sm:px-6">
        <div>
          <h2 id="students-title" className="text-sm font-bold text-heading">
            {t('groups.page.students')}
          </h2>
          <p className="mt-0.5 text-[11px] text-slate-500">{t('groups.page.studentsSub', { members: g.members, capacity: g.capacity })}</p>
        </div>
        {editable && (
          <Button size="sm" onClick={() => (data.available.length ? setAdding(true) : toast.error(t('groups.page.noneAvailable')))}>
            <Plus aria-hidden />
            {t('groups.page.add')}
          </Button>
        )}
      </div>
      <DataTable
        data={data.students}
        columns={columns}
        rowKey={s => s.id}
        rowLabel={s => s.name}
        empty={{ text: t('groups.page.empty') }}
        actions={editable ? s => [{ label: t('groups.page.remove'), hint: t('groups.page.removeHint'), icon: UserMinus, onSelect: () => setRemoving(s) }] : undefined}
      />
      {center && <AddToGroupDialog open={adding} centerId={center.id} data={data} onClose={() => setAdding(false)} />}
      <AlertDialog open={!!removing} onOpenChange={o => !o && !isLoading && setRemoving(null)}>
        <AlertDialogContent className="[--dialog-p:--spacing(6)]">
          <AlertDialogHeader>
            <AlertDialogTitle>{t('groups.page.removeTitle', { name: removing?.name ?? '' })}</AlertDialogTitle>
            <AlertDialogDescription>{t('groups.page.removeNote')}</AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel disabled={isLoading}>{t('common.cancel')}</AlertDialogCancel>
            <Button variant="destructive" onClick={confirm} disabled={isLoading}>
              {t('groups.page.removeSubmit')}
            </Button>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </Panel>
  )
}

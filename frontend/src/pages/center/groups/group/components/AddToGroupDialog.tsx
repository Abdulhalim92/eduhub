/* Добавление ученика в группу: выбор из активных учеников центра. Мест нет, ученик заблокирован, группа в архиве — отказ сервера. */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria } from '@/global/components/form-styles'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useAddGroupStudentMutation } from '../../api/groupsApi'
import type { GroupDetail } from '../../api/types'
import { FormSelect } from '@/global/components/Select'
import { formatPhone } from '@/lib/format'

export function AddToGroupDialog({ open, centerId, data, onClose }: { open: boolean; centerId: number; data: GroupDetail; onClose: () => void }) {
  const { t } = useTranslation()
  const [add, { isLoading }] = useAddGroupStudentMutation()
  const g = data.group
  return (
    <FormDialog open={open} busy={isLoading} onClose={onClose} title={t('groups.page.addTitle')} text={g.name}>
      {open && <AddForm centerId={centerId} data={data} busy={isLoading} add={add} onClose={onClose} />}
    </FormDialog>
  )
}

function AddForm({ centerId, data, busy, add, onClose }: { centerId: number; data: GroupDetail; busy: boolean; add: ReturnType<typeof useAddGroupStudentMutation>[0]; onClose: () => void }) {
  const { t } = useTranslation()
  const g = data.group
  const { control, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { studentId: String(data.available[0]?.id ?? '') } })
  const error = formState.errors.studentId?.message
  const onSubmit = handleSubmit(async v => {
    const ok = await submitForm(() => add({ centerId, id: g.id, studentId: Number(v.studentId) }).unwrap(), err => applyServerErrors(err, setError, ['studentId']), t('common.saveError'))
    if (ok === undefined) return
    toast.success(t('groups.page.added'))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <p className="rounded-xl border border-slate-200 bg-slate-50 p-3 text-[11px] leading-relaxed text-slate-600">{t('groups.page.addNote', { count: g.capacity - g.members })}</p>
      <Field label={t('groups.page.student')} htmlFor="gs-student" required error={error}>
        <FormSelect control={control} name="studentId" {...fieldAria('gs-student', error)} onValueChange={() => clearErrors('studentId')}>
          {data.available.map(s => (
            <option key={s.id} value={s.id}>
              {s.phone ? `${s.name} · ${formatPhone(s.phone)}` : s.name}
            </option>
          ))}
        </FormSelect>
      </Field>
      <FormFooter busy={busy} onCancel={onClose} submit={t('users.form.submit')} />
    </form>
  )
}

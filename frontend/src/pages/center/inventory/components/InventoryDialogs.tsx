/* Новый актив (название, категория) и выдача ученику или сотруднику с комментарием. Ошибки сервера — под полями. */
import { useForm, useWatch } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { useGetStaffDirectoryQuery } from '@/features/cabinet/api/directoryApi'
import { GroupStudentFields } from '@/features/cabinet/GroupStudentFields'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useCreateAssetMutation, useIssueAssetMutation } from '../api/inventoryApi'
import type { Asset, HolderKind } from '../api/types'
import { FormSelect } from '@/global/components/Select'

export type InventoryDialog = { kind: 'create' } | { kind: 'issue'; asset: Asset }

export function InventoryDialogs({ dialog, centerId, onClose }: { dialog: InventoryDialog | null; centerId: number; onClose: () => void }) {
  const { t } = useTranslation()
  return (
    <FormDialog open={!!dialog} busy={false} onClose={onClose} title={dialog ? t(`inventory.dialogs.${dialog.kind}`) : ''} text={dialog?.kind === 'issue' ? dialog.asset.name : t('inventory.dialogs.createText')}>
      {dialog?.kind === 'create' && <CreateForm centerId={centerId} onClose={onClose} />}
      {dialog?.kind === 'issue' && <IssueForm key={dialog.asset.id} centerId={centerId} asset={dialog.asset} onClose={onClose} />}
    </FormDialog>
  )
}

function CreateForm({ centerId, onClose }: { centerId: number; onClose: () => void }) {
  const { t } = useTranslation()
  const [create, { isLoading }] = useCreateAssetMutation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { name: '', category: '' } })
  const e = formState.errors
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(() => create({ centerId, name: v.name.trim(), category: v.category.trim() }).unwrap(), err => applyServerErrors(err, setError, ['name', 'category']), t('common.saveError'))
    if (!res) return
    toast.success(t('inventory.created', { name: res.name }))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('inventory.fields.name')} htmlFor="as-name" required error={e.name?.message}>
        <input placeholder={t('inventory.fields.namePlaceholder')} className={inputClass(e.name)} {...fieldAria('as-name', e.name?.message)} {...register('name', { onChange: () => clearErrors('name') })} />
      </Field>
      <Field label={t('inventory.fields.category')} htmlFor="as-category" required error={e.category?.message}>
        <input placeholder={t('inventory.fields.categoryPlaceholder')} className={inputClass(e.category)} {...fieldAria('as-category', e.category?.message)} {...register('category', { onChange: () => clearErrors('category') })} />
      </Field>
      <FormFooter busy={isLoading} onCancel={onClose} submit={t('inventory.dialogs.createSubmit')} />
    </form>
  )
}

type IssueValues = { holderKind: HolderKind; groupId: string; studentId: string; staffId: string; note: string }

function IssueForm({ centerId, asset, onClose }: { centerId: number; asset: Asset; onClose: () => void }) {
  const { t } = useTranslation()
  const [issue, { isLoading }] = useIssueAssetMutation()
  const staff = useGetStaffDirectoryQuery(centerId).data ?? []
  const { register, handleSubmit, setValue, setError, clearErrors, control, formState } = useForm<IssueValues>({ defaultValues: { holderKind: 'student', groupId: '', studentId: '', staffId: '', note: '' } })
  const e = formState.errors
  const [kind, groupId, studentId] = useWatch({ control, name: ['holderKind', 'groupId', 'studentId'] })
  const onSubmit = handleSubmit(async v => {
    const holderId = Number(v.holderKind === 'student' ? v.studentId : v.staffId) || 0
    const res = await submitForm(
      () => issue({ centerId, assetId: asset.id, holderKind: v.holderKind, holderId, note: v.note.trim() }).unwrap(),
      err => {
        // ошибка держателя с сервера (holderId) — под тем полем, которое выбирает держателя
        const fields = (err as { fields?: Record<string, string> }).fields
        if (fields?.holderId) setError(v.holderKind === 'student' ? 'studentId' : 'staffId', { message: fields.holderId })
        return applyServerErrors(err, setError, ['holderKind', 'note']) || !!fields?.holderId
      },
      t('common.saveError'),
    )
    if (!res) return
    toast.success(t('inventory.issued', { name: asset.name }))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('inventory.fields.holderKind')} htmlFor="is-kind" required error={e.holderKind?.message}>
        <FormSelect control={control} name="holderKind" {...fieldAria('is-kind', e.holderKind?.message)}>
          <option value="student">{t('inventory.holders.student')}</option>
          <option value="staff">{t('inventory.holders.staff')}</option>
        </FormSelect>
      </Field>
      {kind === 'student' ? (
        <GroupStudentFields
          centerId={centerId}
          groupId={groupId}
          studentId={studentId}
          onGroup={id => setValue('groupId', id)}
          onStudent={id => {
            setValue('studentId', id)
            clearErrors('studentId')
          }}
          errors={{ studentId: e.studentId?.message }}
        />
      ) : (
        <Field label={t('inventory.holders.staff')} htmlFor="is-staff" required error={e.staffId?.message}>
          <FormSelect control={control} name="staffId" {...fieldAria('is-staff', e.staffId?.message)} onValueChange={() => clearErrors('staffId')}>
            <option value="">{t('inventory.fields.chooseStaff')}</option>
            {staff.map(s => (
              <option key={s.id} value={s.id}>
                {s.name}
              </option>
            ))}
          </FormSelect>
        </Field>
      )}
      <Field label={t('inventory.fields.note')} htmlFor="is-note" optional error={e.note?.message}>
        <input placeholder={t('inventory.fields.notePlaceholder')} className={inputClass(e.note)} {...fieldAria('is-note', e.note?.message)} {...register('note')} />
      </Field>
      <FormFooter busy={isLoading} onCancel={onClose} submit={t('inventory.dialogs.issueSubmit')} />
    </form>
  )
}

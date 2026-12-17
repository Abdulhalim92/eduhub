/* Схема зарплаты преподавателя (CTR-PAY-010): по умолчанию или для группы; тип и ставка.
   Сервер хранит одну схему на пару «преподаватель + группа»: сохранение заменяет прежнюю. При изменении пара не меняется. */
import { useForm, useWatch } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { ChoiceCard } from '@/global/components/ChoiceCard'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import type { DirectoryGroup } from '@/features/cabinet/api/directoryApi'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useSaveSchemeMutation } from '../api/salaryApi'
import type { SalaryScheme, SchemeType, Teacher } from '../api/types'
import { schemeTerms } from './terms'
import { FormSelect } from '@/global/components/Select'

const TYPES: SchemeType[] = ['fixed', 'perhead', 'revshare']

export type SchemeDialogState = { scheme?: SalaryScheme; teacherId?: number }

type Props = {
  state: SchemeDialogState | null
  centerId: number
  teachers: Teacher[]
  groups: DirectoryGroup[]
  teacher: (id: number) => string
  group: (id: number) => string
  onClose: () => void
}

export function SchemeDialog({ state, centerId, teachers, groups, teacher, group, onClose }: Props) {
  const { t } = useTranslation()
  const s = state?.scheme
  const text = s ? `${teacher(s.teacherId)} · ${s.groupId ? group(s.groupId) : t('salary.byDefault')}` : t('salary.dialog.text')
  return (
    <FormDialog open={!!state} busy={false} onClose={onClose} title={s ? t('salary.dialog.edit') : t('salary.dialog.add')} text={text}>
      {state && <SchemeForm key={s?.id ?? 'new'} state={state} centerId={centerId} teachers={teachers} groups={groups} onClose={onClose} />}
    </FormDialog>
  )
}

type Values = { teacherId: string; groupId: string; type: SchemeType; rate: string; percent: string; lessonPrice: string }
type Key = keyof Values

function SchemeForm({ state, centerId, teachers, groups, onClose }: { state: SchemeDialogState; centerId: number; teachers: Teacher[]; groups: DirectoryGroup[]; onClose: () => void }) {
  const { t } = useTranslation()
  const [save, { isLoading }] = useSaveSchemeMutation()
  const s = state.scheme
  const active = teachers.filter(x => x.active)
  const { register, handleSubmit, setError, clearErrors, setValue, control, formState } = useForm<Values>({
    defaultValues: {
      teacherId: String(s?.teacherId ?? state.teacherId ?? active[0]?.id ?? ''),
      groupId: s?.groupId ? String(s.groupId) : '',
      type: s?.type ?? 'fixed',
      rate: s && s.type !== 'revshare' ? String(s.rate) : '',
      percent: s?.type === 'revshare' ? String(s.percent) : '',
      lessonPrice: s?.type === 'revshare' ? String(s.lessonPrice) : '',
    },
  })
  const e = formState.errors
  const [type, rate, percent, lessonPrice] = useWatch({ control, name: ['type', 'rate', 'percent', 'lessonPrice'] })
  const num = (v: string) => (v === '' ? 0 : Number(v))
  const preview = schemeTerms(t, { type, rate: num(rate), percent: num(percent), lessonPrice: num(lessonPrice) })

  const onSubmit = handleSubmit(async v => {
    const body = {
      centerId,
      teacherId: Number(v.teacherId),
      groupId: v.groupId ? Number(v.groupId) : null,
      type: v.type,
      rate: v.type === 'revshare' ? 0 : num(v.rate),
      percent: v.type === 'revshare' ? num(v.percent) : 0,
      lessonPrice: v.type === 'revshare' ? num(v.lessonPrice) : 0,
    }
    const res = await submitForm(() => save(body).unwrap(), err => applyServerErrors(err, setError, ['teacherId', 'groupId', 'type', 'rate', 'percent', 'lessonPrice']), t('common.saveError'))
    if (!res) return
    toast.success(t('salary.saved'))
    onClose()
  })
  const reg = (k: Key) => ({ className: inputClass(e[k]), ...fieldAria(`sc-${k}`, e[k]?.message), ...register(k, { onChange: () => clearErrors(k) }) })
  const sel = (k: Parameters<typeof reg>[0]) => ({ control, name: k, onValueChange: () => clearErrors(k), ...fieldAria(`sc-${k}`, e[k]?.message) })

  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      {!s && (
        <div className="grid gap-4 sm:grid-cols-2">
          <Field label={t('salary.fields.teacher')} htmlFor="sc-teacherId" required error={e.teacherId?.message} hint={active.length ? undefined : t('salary.dialog.noTeachers')}>
            <FormSelect {...sel('teacherId')}>
              {active.map(x => (
                <option key={x.id} value={x.id}>
                  {x.name}
                </option>
              ))}
            </FormSelect>
          </Field>
          <Field label={t('salary.fields.group')} htmlFor="sc-groupId" error={e.groupId?.message}>
            <FormSelect {...sel('groupId')}>
              <option value="">{t('salary.byDefaultLong')}</option>
              {groups.map(g => (
                <option key={g.id} value={g.id}>
                  {g.name}
                </option>
              ))}
            </FormSelect>
          </Field>
        </div>
      )}
      <fieldset className="flex flex-col gap-2">
        <legend className="mb-2 text-xs font-semibold text-heading">{t('salary.fields.type')}</legend>
        <div role="radiogroup" aria-label={t('salary.fields.type')} className="flex flex-col gap-2">
          {TYPES.map(x => (
            <ChoiceCard
              key={x}
              checked={type === x}
              onSelect={() => {
                setValue('type', x)
                clearErrors('type')
              }}
              title={t(`salary.types.${x}`)}
            >
              {t(`salary.typeHints.${x}`)}
            </ChoiceCard>
          ))}
        </div>
        {e.type?.message && <p className="text-[11px] text-rose-600">{e.type.message}</p>}
      </fieldset>
      {type === 'revshare' ? (
        <div className="grid grid-cols-2 gap-4">
          <Field label={t('salary.fields.percent')} htmlFor="sc-percent" required error={e.percent?.message}>
            <input type="number" inputMode="numeric" min={1} max={100} {...reg('percent')} />
          </Field>
          <Field label={t('salary.fields.lessonPrice')} htmlFor="sc-lessonPrice" required error={e.lessonPrice?.message}>
            <input type="number" inputMode="numeric" min={0} {...reg('lessonPrice')} />
          </Field>
        </div>
      ) : (
        <Field label={t(type === 'fixed' ? 'salary.fields.rateLesson' : 'salary.fields.rateHead')} htmlFor="sc-rate" required error={e.rate?.message}>
          <input type="number" inputMode="numeric" min={0} {...reg('rate')} />
        </Field>
      )}
      <p className="rounded-xl border border-slate-200 bg-slate-50 p-3 text-[11px] leading-relaxed text-slate-600">{t('salary.dialog.preview', { terms: preview })}</p>
      <FormFooter busy={isLoading} onCancel={onClose} submit={t('salary.dialog.submit')} />
    </form>
  )
}

/* Создание и правка группы (CTR-GRP-010, CTR-SCH-010). Все проверки — на сервере: даты, преподаватель центра, формат времени,
   длительность 30–240 мин, пересечение занятий преподавателя (BR-024), места не меньше состава. Ошибки — под полями. */
import type { ReactNode } from 'react'
import { useForm, type Control } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useCreateGroupMutation, useUpdateGroupMutation } from '../api/groupsApi'
import type { Group, GroupInput, GroupOptions } from '../api/types'
import { FormSelect } from '@/global/components/Select'
import { DaysPicker } from './DaysPicker'

type Props = { open: boolean; centerId: number; options: GroupOptions; group?: Group; onClose: () => void }

export function GroupFormDialog({ open, centerId, options, group, onClose }: Props) {
  const { t } = useTranslation()
  const [create, c] = useCreateGroupMutation()
  const [update, u] = useUpdateGroupMutation()
  const busy = c.isLoading || u.isLoading
  return (
    <FormDialog open={open} busy={busy} onClose={onClose} title={group ? t('groups.form.editTitle') : t('groups.form.addTitle')} text={group ? group.name : t('groups.form.addText')}>
      {open && (
        <GroupForm
          key={group?.id ?? 'new'}
          options={options}
          group={group}
          busy={busy}
          onCancel={onClose}
          save={v => (group ? update({ centerId, id: group.id, ...v }).unwrap() : create({ centerId, ...v }).unwrap())}
          onSaved={() => {
            toast.success(group ? t('groups.form.saved') : t('groups.form.added'))
            onClose()
          }}
        />
      )}
    </FormDialog>
  )
}

type Values = Record<Exclude<keyof GroupInput, 'status'>, string> & { status: string }

/** Дни формы («1,3») → массив для сервера. */
const daysList = (csv: string) => (csv ? csv.split(',').map(Number) : [])
const NUMBERS = ['teacherId', 'durationMin', 'hwPoints', 'visitPoints', 'examDay', 'examPoints', 'capacity', 'price'] as const
const day = (iso: string) => iso.slice(0, 10)
const inDays = (n: number) => new Date(Date.now() + n * 864e5).toISOString().slice(0, 10)

function defaults(o: GroupOptions, g?: Group): Values {
  return {
    name: g?.name ?? '',
    course: g?.course ?? '',
    branch: g?.branch ?? o.branches[0] ?? '',
    teacherId: g ? String(g.teacherId) : '',
    days: g ? g.days.join(',') : '0,2,4',
    startTime: g?.startTime ?? '10:00',
    durationMin: String(g?.durationMin ?? 90),
    hwPoints: String(g?.hwPoints ?? 10),
    visitPoints: String(g?.visitPoints ?? 1),
    examDay: String(g?.examDay ?? 0),
    examPoints: String(g?.examPoints ?? 100),
    capacity: String(g?.capacity ?? 20),
    price: String(g?.price ?? 0),
    startsAt: g ? day(g.startsAt) : inDays(0),
    endsAt: g ? day(g.endsAt) : inDays(90),
    status: g?.status ?? 'active',
  }
}

type FormProps = { options: GroupOptions; group?: Group; busy: boolean; onCancel: () => void; save: (v: GroupInput) => Promise<unknown>; onSaved: () => void }

function GroupForm({ options: o, group, busy, onCancel, save, onSaved }: FormProps) {
  const { t } = useTranslation()
  const { control, register, handleSubmit, setError, clearErrors, formState } = useForm<Values>({ defaultValues: defaults(o, group) })
  const e = formState.errors
  // филиал группы мог пропасть из справочника — оставляем его в списке, чтобы правка не меняла филиал молча
  const branches = group && !o.branches.includes(group.branch) ? [group.branch, ...o.branches] : o.branches
  const order = Object.keys(defaults(o)) as (keyof Values)[]

  const onSubmit = handleSubmit(async v => {
    const body = { ...v, name: v.name.trim(), course: v.course.trim(), days: daysList(v.days), ...Object.fromEntries(NUMBERS.map(k => [k, v[k] === '' ? NaN : Number(v[k])])) } as unknown as GroupInput
    if (!group) delete body.status
    const ok = await submitForm(() => save(body), err => applyServerErrors(err, setError, order), t('common.saveError'))
    if (ok !== undefined) onSaved()
  })

  const field = (key: keyof Values, label: string, control: ReactNode, opts: { required?: boolean; hint?: string } = {}) => (
    <Field label={label} htmlFor={`grp-${key}`} required={opts.required} hint={opts.hint} error={e[key]?.message}>
      {control}
    </Field>
  )
  const reg = (key: keyof Values, hint = false) => ({ className: inputClass(e[key]), ...fieldAria(`grp-${key}`, e[key]?.message, hint), ...register(key, { onChange: () => clearErrors(key) }) })
  const sel = (k: Parameters<typeof reg>[0]) => ({ control, name: k, onValueChange: () => clearErrors(k), ...fieldAria(`grp-${k}`, e[k]?.message) })
  const input = (key: keyof Values, label: string, props: { type?: string; placeholder?: string; required?: boolean; hint?: string } = {}) =>
    field(key, label, <input type={props.type ?? 'text'} placeholder={props.placeholder} inputMode={props.type === 'number' ? 'numeric' : undefined} {...reg(key, !!props.hint)} />, props)

  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      {input('name', t('groups.form.name'), { placeholder: t('groups.form.namePlaceholder'), required: true })}
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
        {input('course', t('groups.form.course'), { placeholder: t('groups.form.coursePlaceholder'), required: true })}
        {field(
          'branch',
          t('groups.form.branch'),
          <FormSelect {...sel('branch')}>
            {branches.map(b => (
              <option key={b} value={b}>
                {b}
              </option>
            ))}
          </FormSelect>,
          { required: true },
        )}
      </div>
      {field(
        'teacherId',
        t('groups.form.teacher'),
        <FormSelect {...sel('teacherId')}>
          <option value="">{t('groups.form.choose')}</option>
          {o.teachers.map(x => (
            <option key={x.id} value={x.id}>
              {x.name}
            </option>
          ))}
        </FormSelect>,
        { required: true },
      )}
      {field(
        'days',
        t('groups.form.schedule'),
        <DaysPicker
          control={control as unknown as Control<Record<string, string>>}
          name="days"
          days={o.days}
          presets={o.schedules}
          onChange={() => clearErrors('days')}
          describedBy={e.days ? 'grp-days-error' : undefined}
          invalid={!!e.days}
        />,
        { required: true },
      )}
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
        {input('startTime', t('groups.form.startTime'), { placeholder: '18:00', required: true })}
        {input('durationMin', t('groups.form.duration'), { type: 'number', required: true })}
      </div>
      <div className="grid grid-cols-2 gap-4">
        {input('hwPoints', t('groups.form.hwPoints'), { type: 'number' })}
        {input('visitPoints', t('groups.form.visitPoints'), { type: 'number' })}
        {field(
          'examDay',
          t('groups.form.examDay'),
          <FormSelect {...sel('examDay')}>
            {o.days.map((d, i) => (
              <option key={d} value={i}>
                {d}
              </option>
            ))}
          </FormSelect>,
        )}
        {input('examPoints', t('groups.form.examPoints'), { type: 'number' })}
      </div>
      <div className="grid grid-cols-2 gap-4">
        {input('capacity', t('groups.form.capacity'), { type: 'number', required: true })}
        {input('price', t('groups.form.price'), { type: 'number', hint: t('groups.form.priceHint') })}
      </div>
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
        {input('startsAt', t('groups.form.startsAt'), { type: 'date', required: true })}
        {input('endsAt', t('groups.form.endsAt'), { type: 'date', required: true })}
      </div>
      {group &&
        field(
          'status',
          t('groups.form.status'),
          <FormSelect {...sel('status')}>
            <option value="active">{t('groups.status.active')}</option>
            <option value="archived">{t('groups.status.archived')}</option>
          </FormSelect>,
        )}
      <FormFooter busy={busy} onCancel={onCancel} submit={group ? t('groups.form.save') : t('groups.form.add')} />
    </form>
  )
}

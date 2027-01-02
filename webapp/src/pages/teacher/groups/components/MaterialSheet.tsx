/* Материал группы (LRN-TCH-030, BR-065): содержимое, видимость в этой группе («Опубликован» / «Черновик», дата открытия),
   «Кто открыл» и напоминание не открывшим. Видимость задаётся только для этой группы: курс и другие группы не меняются. */
import { BellRing } from 'lucide-react'
import { useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { isApiError } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { Field } from '@/global/components/Field'
import { FormDialog } from '@/global/components/FormDialog'
import { MaterialContent } from '@/global/components/MaterialContent'
import { QueryError } from '@/global/components/QueryError'
import { Segmented } from '@/global/components/Segmented'
import { StatusBadge } from '@/global/components/StatusBadge'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { parseDay, useDates } from '@/lib/dates'
import { submitForm } from '@/lib/submit-form'
import { useGroupMaterialQuery, useRemindMaterialMutation, useSetMaterialVisibilityMutation } from '../../api/teacherApi'
import type { GroupMaterialDetail, MaterialStatus } from '../../api/types'
import { VIS_TONE, visState } from '../../lib/groupMaterials'

type Props = { groupId: number; id: number; name: string; onClose: () => void }

export function MaterialSheet({ groupId, id, name, onClose }: Props) {
  const { t } = useTranslation()
  const q = useGroupMaterialQuery({ groupId, id })
  return (
    <FormDialog open busy={false} onClose={onClose} title={name} text={q.data?.lesson ? t('teacher.groupMaterials.lesson', { name: q.data.lesson }) : undefined}>
      {q.error && !q.data ? (
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      ) : !q.data ? (
        <div className="h-40 animate-pulse rounded-xl bg-slate-100" aria-busy />
      ) : (
        <Body groupId={groupId} m={q.data} />
      )}
    </FormDialog>
  )
}

function Body({ groupId, m }: { groupId: number; m: GroupMaterialDetail }) {
  const { t } = useTranslation()
  const dates = useDates()
  const opened = m.views.filter(v => v.openedAt).length
  const state = visState(m)
  return (
    <div className="flex flex-col gap-5">
      <section className="flex flex-col gap-2">
        <div className="flex items-center gap-2">
          <h3 className="text-xs font-bold text-heading">{t('teacher.groupMaterials.visibility')}</h3>
          <StatusBadge tone={VIS_TONE[state]}>
            {state === 'scheduled' && m.openAt ? t('teacher.groupMaterials.state.scheduledOn', { date: dates.dayMonth(parseDay(m.openAt)) }) : t(`teacher.groupMaterials.state.${state}`)}
          </StatusBadge>
        </div>
        {/* после сохранения сервер возвращает итог: новый ключ сбрасывает форму к нему */}
        <VisibilityForm key={`${m.status}:${m.openAt ?? ''}`} groupId={groupId} m={m} />
      </section>
      <section className="flex flex-col gap-2">
        <h3 className="text-xs font-bold text-heading">{t('teacher.groupMaterials.content')}</h3>
        <MaterialContent content={m} />
      </section>
      <section className="flex flex-col gap-2">
        <div className="flex items-center justify-between gap-2">
          <h3 className="text-xs font-bold text-heading">{t('teacher.groupMaterials.whoOpened', { opened, total: m.views.length })}</h3>
          <RemindButton groupId={groupId} m={m} unopened={m.views.length - opened} />
        </div>
        {m.views.length === 0 ? (
          <p className="text-xs text-slate-500">{t('teacher.groupMaterials.noStudents')}</p>
        ) : (
          <ul className="divide-y divide-slate-100 rounded-xl border border-slate-100">
            {m.views.map(v => (
              <li key={v.studentId} className="flex items-center justify-between gap-3 px-3 py-2 text-sm">
                <span className="min-w-0 truncate text-heading">{v.name}</span>
                {v.openedAt ? (
                  <span className="shrink-0 text-[11px] text-slate-500">{dates.dateTime(v.openedAt)}</span>
                ) : (
                  <StatusBadge tone="amber">{t('teacher.groupMaterials.notOpened')}</StatusBadge>
                )}
              </li>
            ))}
          </ul>
        )}
      </section>
    </div>
  )
}

function VisibilityForm({ groupId, m }: { groupId: number; m: GroupMaterialDetail }) {
  const { t } = useTranslation()
  const [status, setStatus] = useState<MaterialStatus>(m.status)
  const [openAt, setOpenAt] = useState(m.openAt ?? '')
  const [error, setError] = useState('')
  const [save, { isLoading }] = useSetMaterialVisibilityMutation()
  const dirty = status !== m.status || (status === 'published' && openAt !== (m.openAt ?? ''))

  const submit = async (e: FormEvent) => {
    e.preventDefault()
    const ok = await submitForm(
      () => save({ groupId, id: m.id, status, openAt: status === 'published' && openAt ? openAt : null }).unwrap(),
      err => {
        if (!isApiError(err) || !err.fields.openAt) return false
        setError(err.fields.openAt || err.message)
        return true
      },
      t('common.saveError'),
    )
    if (ok) toast.success(t('teacher.groupMaterials.saved'))
  }

  return (
    <form onSubmit={submit} className="flex flex-col gap-3" noValidate>
      <Segmented
        label={t('teacher.groupMaterials.visibility')}
        value={status}
        options={(['published', 'draft'] as const).map(v => ({ value: v, label: t(`teacher.groupMaterials.status.${v}`) }))}
        onChange={v => setStatus(v)}
      />
      {status === 'published' && (
        <Field label={t('teacher.groupMaterials.openAt')} htmlFor="material-open-at" optional hint={t('teacher.groupMaterials.openAtHint')} error={error}>
          <input
            {...fieldAria('material-open-at', error)}
            type="date"
            value={openAt}
            onChange={e => {
              setOpenAt(e.target.value)
              setError('')
            }}
            className={inputClass(error)}
          />
        </Field>
      )}
      {status === 'draft' && <p className="text-[11px] text-slate-500">{t('teacher.groupMaterials.draftHint')}</p>}
      <Button type="submit" size="sm" className="self-start" disabled={!dirty || isLoading}>
        {isLoading ? t('common.saving') : t('teacher.groupMaterials.save')}
      </Button>
    </form>
  )
}

function RemindButton({ groupId, m, unopened }: { groupId: number; m: GroupMaterialDetail; unopened: number }) {
  const { t } = useTranslation()
  const [remind, { isLoading }] = useRemindMaterialMutation()
  if (!m.visibleNow || unopened === 0) return null
  const run = async () => {
    try {
      const r = await remind({ groupId, id: m.id }).unwrap()
      toast.success(r.sent > 0 ? t('teacher.groupMaterials.reminded', { count: r.sent }) : t('teacher.groupMaterials.remindedNone'))
    } catch (e) {
      toast.error(isApiError(e) ? e.message : t('common.saveError'))
    }
  }
  return (
    <Button type="button" size="sm" variant="outline" onClick={run} disabled={isLoading}>
      <BellRing className="size-4" aria-hidden />
      {t('teacher.groupMaterials.remind')}
    </Button>
  )
}

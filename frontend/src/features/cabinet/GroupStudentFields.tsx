/* Выбор «группа → ученик» для финансовых форм: начисление и долг ведутся на связку «ученик + группа» (BR-028).
   Значения — строки id (пусто — не выбрано); ошибки сервера — под полями groupId / studentId. */
import { useTranslation } from 'react-i18next'
import { Field } from '@/global/components/Field'
import { fieldAria } from '@/global/components/form-styles'
import { Select } from '@/global/components/Select'
import { useGetGroupDirectoryQuery, useGetGroupStudentsQuery } from './api/directoryApi'

type Props = {
  centerId: number
  groupId: string
  studentId: string
  onGroup: (id: string) => void
  onStudent: (id: string) => void
  errors: { groupId?: string; studentId?: string }
  /** Группа обязательна (начисление) или нет (платёж без группы). */
  groupRequired?: boolean
}

export function GroupStudentFields({ centerId, groupId, studentId, onGroup, onStudent, errors, groupRequired = true }: Props) {
  const { t } = useTranslation()
  const groups = useGetGroupDirectoryQuery(centerId).data ?? []
  const students = useGetGroupStudentsQuery({ centerId, groupId: Number(groupId) }, { skip: !groupId }).data ?? []
  return (
    <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
      <Field label={t('finance2.fields.group')} htmlFor="gs-group" required={groupRequired} error={errors.groupId}>
        <Select
          value={groupId}
          onChange={v => {
            onGroup(v)
            onStudent('')
          }}
          {...fieldAria('gs-group', errors.groupId)}
        >
          <option value="">{t('finance2.fields.chooseGroup')}</option>
          {groups.map(g => (
            <option key={g.id} value={g.id}>
              {g.name}
            </option>
          ))}
        </Select>
      </Field>
      <Field label={t('finance2.fields.student')} htmlFor="gs-student" required error={errors.studentId}>
        <Select value={studentId} onChange={onStudent} disabled={!groupId} {...fieldAria('gs-student', errors.studentId)}>
          <option value="">{groupId ? t('finance2.fields.chooseStudent') : t('finance2.fields.groupFirst')}</option>
          {students.map(s => (
            <option key={s.id} value={s.id}>
              {s.name}
            </option>
          ))}
        </Select>
      </Field>
    </div>
  )
}

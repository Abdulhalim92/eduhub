/* Окна настроек выдачи теста (BR-048, BR-066): выдача теста прикреплённого курса группе копией и правка настроек уже выданного
   теста. Проверки — подсказки; правила и ошибки полей — от сервера. */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import { toast } from 'sonner'
import { errorMessage, isApiError } from '@/api/errors'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { Select } from '@/global/components/Select'
import { useIssueCourseTestMutation, useUpdateTestSettingsMutation } from '../../api/teacherApi'
import type { TeacherTest } from '../../api/types'
import { newSettings, type SettingsDraft, settingsFromTest, settingsProblem, toSettings } from '../../lib/testSettings'
import { SettingsFields } from './SettingsFields'

type ServerField = { field: string; message: string } | null

/** Ошибка поля — под полем, прочие — тостом. */
function useServerField() {
  const { t } = useTranslation()
  const [serverField, setServerField] = useState<ServerField>(null)
  const handle = (err: unknown) => {
    const field = isApiError(err) ? Object.keys(err.fields)[0] : undefined
    if (field && isApiError(err)) setServerField({ field, message: err.message })
    else toast.error(errorMessage(err, t('common.saveError')))
  }
  return { serverField, setServerField, handle }
}

export function IssueCourseTestDialog({ groupId, tests, onClose }: { groupId: number; tests: { id: number; name: string }[]; onClose: () => void }) {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const [materialId, setMaterialId] = useState(tests[0]?.id ?? 0)
  const [isExam, setIsExam] = useState(false)
  const [settings, setSettings] = useState<SettingsDraft>(newSettings)
  const [tried, setTried] = useState(false)
  const { serverField, setServerField, handle } = useServerField()
  const [issue, { isLoading }] = useIssueCourseTestMutation()

  const submit = async (e: React.FormEvent) => {
    e.preventDefault()
    setTried(true)
    setServerField(null)
    if (!materialId || settingsProblem(settings)) return
    try {
      const test = await issue({ groupId, materialId, lessonId: null, isExam, ...toSettings(settings) }).unwrap()
      toast.success(t('teacher.tests.issue.done'))
      navigate(`/teacher/tests/${test.id}`)
    } catch (err) {
      handle(err)
    }
  }

  return (
    <FormDialog open busy={isLoading} onClose={onClose} title={t('teacher.tests.issue.title')} text={t('teacher.tests.issue.text')}>
      <form onSubmit={submit} className="flex flex-col gap-3" noValidate>
        <Field label={t('teacher.tests.issue.test')} htmlFor="issue-test" required error={serverField?.field === 'materialId' ? serverField.message : undefined}>
          <Select id="issue-test" value={String(materialId)} onChange={v => setMaterialId(Number(v))} size="md">
            {tests.map(x => (
              <option key={x.id} value={String(x.id)}>
                {x.name}
              </option>
            ))}
          </Select>
        </Field>
        <SettingsFields idPrefix="issue" value={settings} onChange={p => setSettings(s => ({ ...s, ...p }))} showProblems={tried} serverError={serverField} />
        <label className="flex items-center gap-2 text-xs font-medium text-heading">
          <input type="checkbox" checked={isExam} onChange={e => setIsExam(e.target.checked)} className="size-4 accent-brand" />
          {t('teacher.tests.isExam')}
        </label>
        <FormFooter busy={isLoading} onCancel={onClose} submit={t('teacher.tests.issue.submit')} />
      </form>
    </FormDialog>
  )
}

export function TestSettingsDialog({ test, onClose }: { test: TeacherTest; onClose: () => void }) {
  const { t } = useTranslation()
  const [settings, setSettings] = useState<SettingsDraft>(() => settingsFromTest(test))
  const [tried, setTried] = useState(false)
  const { serverField, setServerField, handle } = useServerField()
  const [update, { isLoading }] = useUpdateTestSettingsMutation()

  const submit = async (e: React.FormEvent) => {
    e.preventDefault()
    setTried(true)
    setServerField(null)
    if (settingsProblem(settings)) return
    try {
      await update({ id: test.id, groupId: test.groupId, ...toSettings(settings) }).unwrap()
      toast.success(t('teacher.tests.settings.saved'))
      onClose()
    } catch (err) {
      handle(err)
    }
  }

  return (
    <FormDialog open busy={isLoading} onClose={onClose} title={t('teacher.tests.settings.title')} text={t('teacher.tests.settings.editText')}>
      <form onSubmit={submit} className="flex flex-col gap-3" noValidate>
        <SettingsFields idPrefix="settings" value={settings} onChange={p => setSettings(s => ({ ...s, ...p }))} showProblems={tried} serverError={serverField} />
        <FormFooter busy={isLoading} onCancel={onClose} submit={t('common.save')} />
      </form>
    </FormDialog>
  )
}

/* Тема занятия (BR-059): урок из программы курса группы или свой текст. Ставится в окне отметок (BR-046); вне окна — только показ.
   Название урока программы подставляет сервер по courseItemId. Без курса группы (или без доступа к нему) — только свой текст. */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage, isApiError } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { Field } from '@/global/components/Field'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { Panel } from '@/global/components/Panel'
import { Segmented } from '@/global/components/Segmented'
import { Select } from '@/global/components/Select'
import { useCourseQuery, useSaveTopicMutation } from '../../api/teacherApi'
import type { CourseContent, Lesson } from '../../api/types'

const TOPIC_MAX = 200

type Mode = 'course' | 'own'

export function TopicCard({ lesson, courseId }: { lesson: Lesson; courseId: number | null }) {
  const { t } = useTranslation()
  const course = useCourseQuery(courseId ?? 0, { skip: courseId === null })
  const items = programItems(course.data?.content ?? null)
  const hasProgram = items.length > 0
  const [mode, setMode] = useState<Mode>(lesson.courseItemId !== null ? 'course' : 'own')
  const [topic, setTopic] = useState(lesson.courseItemId === null ? lesson.topic : '')
  const [itemId, setItemId] = useState(lesson.courseItemId !== null ? String(lesson.courseItemId) : '')
  const [error, setError] = useState<{ field: 'topic' | 'courseItemId'; message: string } | null>(null)
  const [save, saving] = useSaveTopicMutation()
  const effectiveMode: Mode = hasProgram ? mode : 'own'

  if (!lesson.editable)
    return (
      <Panel className="p-5">
        <h2 className="text-sm font-bold text-heading">{t('teacher.lesson.topic')}</h2>
        <p className={lesson.topic ? 'mt-1 text-sm text-heading' : 'mt-1 text-sm text-slate-400'}>{lesson.topic || t('teacher.lesson.topicNone')}</p>
      </Panel>
    )

  const onSave = async () => {
    setError(null)
    const body = effectiveMode === 'course' ? { topic: '', courseItemId: itemId ? Number(itemId) : null } : { topic: topic.trim(), courseItemId: null }
    if (effectiveMode === 'course' && body.courseItemId === null) return setError({ field: 'courseItemId', message: t('teacher.lesson.topicPickPlaceholder') })
    try {
      await save({ id: lesson.id, ...body }).unwrap()
      toast.success(t('teacher.lesson.topicSaved'))
    } catch (e) {
      const field = isApiError(e) && e.code === 'VALIDATION' ? (['courseItemId', 'topic'] as const).find(k => e.fields[k]) : undefined
      if (field && isApiError(e)) setError({ field, message: e.fields[field] })
      else toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  return (
    <Panel className="flex flex-col gap-3 p-5">
      <h2 className="text-sm font-bold text-heading">{t('teacher.lesson.topic')}</h2>
      {hasProgram ? (
        <Segmented
          label={t('teacher.lesson.topic')}
          value={effectiveMode}
          onChange={setMode}
          options={[
            { value: 'course', label: t('teacher.lesson.topicFromCourse') },
            { value: 'own', label: t('teacher.lesson.topicOwn') },
          ]}
        />
      ) : (
        courseId === null && <p className="text-xs text-slate-500">{t('teacher.lesson.noCourse')}</p>
      )}
      {effectiveMode === 'course' ? (
        <Field label={t('teacher.lesson.topicPick')} htmlFor="topic-item" error={error?.field === 'courseItemId' ? error.message : undefined}>
          <Select
            id="topic-item"
            value={itemId}
            onChange={setItemId}
            placeholder={t('teacher.lesson.topicPickPlaceholder')}
            aria-invalid={error?.field === 'courseItemId' || undefined}
          >
            {items.map(i => (
              <option key={i.id} value={String(i.id)}>
                {i.label}
              </option>
            ))}
          </Select>
        </Field>
      ) : (
        <Field label={t('teacher.lesson.topicOwn')} htmlFor="topic-text" error={error?.field === 'topic' ? error.message : undefined}>
          <input
            {...fieldAria('topic-text', error?.field === 'topic' ? error.message : undefined)}
            value={topic}
            maxLength={TOPIC_MAX}
            onChange={e => setTopic(e.target.value)}
            placeholder={t('teacher.lesson.topicPlaceholder')}
            className={inputClass(error?.field === 'topic')}
          />
        </Field>
      )}
      <Button variant="outline" className="h-10 self-start px-4" disabled={saving.isLoading} onClick={onSave}>
        {saving.isLoading ? t('common.saving') : t('teacher.lesson.topicSave')}
      </Button>
    </Panel>
  )
}

/** Уроки программы по модулям: «Модуль · Урок». */
function programItems(content: CourseContent | null) {
  return (content?.modules ?? []).flatMap(m => (m.lessons ?? []).map(l => ({ id: l.id, label: `${m.title} · ${l.title}` })))
}

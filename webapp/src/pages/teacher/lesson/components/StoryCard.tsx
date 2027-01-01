/* История урока (LRN-TCH-060): короткий рассказ для учеников и родителей группы. Пишется и правится в окне отметок
   (BR-046) — от «Начать урок» до часа после «Закончить урок»; вне окна — только показ с реакциями. Карточка видна у
   начатого занятия: до начала истории быть не может. */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage, isApiError } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { Field } from '@/global/components/Field'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { useLessonStoryQuery, useSaveLessonStoryMutation } from '../../api/teacherApi'
import type { Lesson, LessonStory, StoryReaction } from '../../api/types'

const STORY_MAX = 2000
const EMOJI: Record<StoryReaction, string> = { like: '👍', love: '❤️', clap: '👏', smile: '😊', wow: '😮' }

function Reactions({ story }: { story: LessonStory }) {
  const { t } = useTranslation()
  const shown = (Object.keys(EMOJI) as StoryReaction[]).filter(r => (story.reactions?.[r] ?? 0) > 0)
  if (shown.length === 0) return <p className="text-[11px] text-slate-500">{t('teacher.story.noReactions')}</p>
  return (
    <ul className="flex flex-wrap gap-1.5" aria-label={t('teacher.story.reactions')}>
      {shown.map(r => (
        <li key={r} className="rounded-full bg-slate-100 px-2 py-0.5 text-xs font-semibold text-heading">
          <span aria-hidden>{EMOJI[r]}</span> {story.reactions?.[r]}
          <span className="sr-only">{t(`teacher.story.reaction.${r}`)}</span>
        </li>
      ))}
    </ul>
  )
}

function Editor({ lesson, story }: { lesson: Lesson; story: LessonStory | null }) {
  const { t } = useTranslation()
  const [text, setText] = useState(story?.text ?? '')
  const [error, setError] = useState('')
  const [save, { isLoading }] = useSaveLessonStoryMutation()
  const length = [...text.trim()].length
  const dirty = text.trim() !== (story?.text ?? '')

  const onSave = async () => {
    if (length < 1 || length > STORY_MAX) return setError(t('teacher.story.range', { max: STORY_MAX }))
    setError('')
    try {
      await save({ id: lesson.id, text: text.trim() }).unwrap()
      toast.success(story ? t('teacher.story.updated') : t('teacher.story.published'))
    } catch (e) {
      if (isApiError(e) && e.fields.text) setError(e.fields.text)
      else toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  return (
    <>
      <Field label={t('teacher.story.label')} htmlFor="lesson-story" hint={t('teacher.story.hint', { n: length, max: STORY_MAX })} error={error}>
        <textarea
          {...fieldAria('lesson-story', error, true)}
          value={text}
          onChange={e => {
            setText(e.target.value)
            setError('')
          }}
          rows={4}
          maxLength={STORY_MAX}
          placeholder={t('teacher.story.placeholder')}
          className={`${inputClass(error)} h-auto py-2`}
        />
      </Field>
      {story && <Reactions story={story} />}
      <Button className="self-start" onClick={onSave} disabled={isLoading || !dirty}>
        {isLoading ? t('common.saving') : story ? t('teacher.story.update') : t('teacher.story.publish')}
      </Button>
    </>
  )
}

export function StoryCard({ lesson }: { lesson: Lesson }) {
  const { t } = useTranslation()
  const q = useLessonStoryQuery(lesson.id, { skip: lesson.startedAt === null })
  if (lesson.startedAt === null) return null
  return (
    <Panel className="flex flex-col gap-3 p-5">
      <div>
        <h2 className="text-sm font-bold text-heading">{t('teacher.story.title')}</h2>
        <p className="mt-0.5 text-[11px] text-slate-500">{t('teacher.story.who')}</p>
      </div>
      {q.error ? (
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      ) : q.isLoading || q.data === undefined ? (
        <div className="h-20 animate-pulse rounded-xl bg-slate-100" aria-busy />
      ) : lesson.editable ? (
        <Editor key={q.data?.updatedAt ?? 'new'} lesson={lesson} story={q.data} />
      ) : q.data ? (
        <>
          <p className="text-sm whitespace-pre-line text-heading">{q.data.text}</p>
          <Reactions story={q.data} />
        </>
      ) : (
        <p className="text-sm text-slate-400">{t('teacher.story.none')}</p>
      )}
    </Panel>
  )
}

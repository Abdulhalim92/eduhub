/* Сдача ДЗ учеником (BR-047, BR-058): текст до 8000 знаков и до 3 файлов по 10 МБ (картинка, PDF, документ Office).
   Файл загружается в хранилище центра: запрос ссылки → PUT по ссылке → подтверждение; уже загруженный файл при повторе
   не грузится снова; имя файла уходит на сервер для подписи. До проверки работу можно сдать заново — прежние файлы
   остаются в списке (их можно открыть или убрать).
   После срока (если центр принимает) сдача помечается «Сдано после срока». */
import { FileText, Paperclip, X } from 'lucide-react'
import { useRef, useState, type ChangeEvent, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage, isApiError } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { Field } from '@/global/components/Field'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { ACCEPT, answerProblem, fileProblem, MAX_FILES, TEXT_MAX, willBeLate } from '@/pages/learner/homework/lib'
import type { LearnerHomework, SubmissionFile } from '@/pages/learner/homework/types'
import { useConfirmUploadMutation, useRequestUploadMutation, useSubmitHomeworkMutation } from '../api/studentApi'
import { MyFiles } from './MyFiles'
import { useFileSize } from './useFileSize'

type Item = { key: string; name: string; file: File; fileId?: number; state: 'ready' | 'uploading' | 'done' | 'error' }


export function SubmitForm({ h, onDone, onBusy }: { h: LearnerHomework; onDone: () => void; onBusy: (b: boolean) => void }) {
  const { t } = useTranslation()
  const resubmit = h.my?.status === 'submitted' || h.my?.status === 'late'
  const [text, setText] = useState(resubmit ? (h.my?.text ?? '') : '')
  // прежние файлы сдачи (при пересдаче) и новые, выбранные сейчас
  const [kept, setKept] = useState<SubmissionFile[]>(() => (resubmit ? (h.my?.files ?? []) : []))
  const [items, setItems] = useState<Item[]>([])
  const size = useFileSize()
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const picker = useRef<HTMLInputElement>(null)
  const [requestUpload] = useRequestUploadMutation()
  const [confirmUpload] = useConfirmUploadMutation()
  const [submit] = useSubmitHomeworkMutation()
  const [now] = useState(() => new Date())
  const late = willBeLate(h, now)

  const patch = (key: string, p: Partial<Item>) => setItems(list => list.map(i => (i.key === key ? { ...i, ...p } : i)))

  const onPick = (e: ChangeEvent<HTMLInputElement>) => {
    const chosen = [...(e.target.files ?? [])]
    e.target.value = ''
    let count = kept.length + items.length
    const added: Item[] = []
    for (const f of chosen) {
      const p = fileProblem(f, count)
      if (p) {
        toast.error(t(`homework.form.fileErrors.${p}`, { name: f.name, max: MAX_FILES }))
        continue
      }
      added.push({ key: crypto.randomUUID(), name: f.name, file: f, state: 'ready' })
      count++
    }
    setItems(list => [...list, ...added])
    setError('')
  }

  /** Загрузить файл, если ещё не загружен; вернуть его id. */
  const upload = async (it: Item): Promise<number> => {
    if (it.fileId) return it.fileId
    const file = it.file
    patch(it.key, { state: 'uploading' })
    try {
      const { fileId, uploadUrl } = await requestUpload({ name: file.name, contentType: file.type, sizeBytes: file.size }).unwrap()
      // ссылка уже подписана: токен приложения хранилищу не передаётся
      const res = await fetch(uploadUrl, { method: 'PUT', body: file, headers: { 'Content-Type': file.type } })
      if (!res.ok) throw new Error(`upload ${res.status}`)
      await confirmUpload(fileId).unwrap()
      patch(it.key, { state: 'done', fileId })
      return fileId
    } catch (e) {
      patch(it.key, { state: 'error' })
      throw e
    }
  }

  const onSubmit = async (e: FormEvent) => {
    e.preventDefault()
    const p = answerProblem(text, kept.length + items.length)
    if (p) return setError(t(`homework.form.errors.${p}`, { max: TEXT_MAX }))
    setBusy(true)
    onBusy(true)
    try {
      const ids: number[] = kept.map(f => f.id)
      for (const it of items) ids.push(await upload(it))
      await submit({ id: h.id, text: text.trim(), fileIds: ids }).unwrap()
      toast.success(late ? t('homework.form.sentLate') : resubmit ? t('homework.form.resent') : t('homework.form.sent'))
      onDone()
    } catch (err) {
      if (isApiError(err) && (err.fields.text || err.fields.fileIds)) setError(err.fields.text || err.fields.fileIds)
      else toast.error(errorMessage(err, t('homework.form.sendError')))
    } finally {
      setBusy(false)
      onBusy(false)
    }
  }

  return (
    <form onSubmit={onSubmit} className="flex flex-col gap-3 border-t border-slate-100 pt-4" noValidate>
      <h3 className="text-sm font-bold text-heading">{resubmit ? t('homework.form.resubmitTitle') : t('homework.form.title')}</h3>
      {resubmit && <p className="text-[11px] text-slate-500">{t('homework.form.resubmitHint')}</p>}
      {late && <p className="rounded-xl bg-amber-50 px-3 py-2 text-xs text-amber-800">{t('homework.form.lateWarning')}</p>}
      <Field label={t('homework.form.answer')} htmlFor="hw-answer" optional error={error}>
        <textarea
          {...fieldAria('hw-answer', error)}
          value={text}
          onChange={e => {
            setText(e.target.value)
            setError('')
          }}
          rows={4}
          maxLength={TEXT_MAX}
          disabled={busy}
          className={`${inputClass(error)} h-auto py-2`}
        />
      </Field>
      <MyFiles hid={h.id} files={kept} disabled={busy} onRemove={id => setKept(list => list.filter(f => f.id !== id))} />
      {items.length > 0 && (
        <ul className="flex flex-col gap-1.5" aria-label={t('homework.form.files')}>
          {items.map(it => (
            <li key={it.key} className="flex items-center gap-2 rounded-xl bg-slate-50 px-3 py-2 text-xs">
              <FileText className="size-4 shrink-0 text-brand" aria-hidden />
              <span className="min-w-0 flex-1 truncate font-semibold text-heading">{it.name}</span>
              <span className={it.state === 'error' ? 'shrink-0 text-rose-600' : 'shrink-0 text-slate-500'}>
                {it.state === 'uploading' ? t('homework.form.uploading') : it.state === 'error' ? t('homework.form.uploadFailed') : size(it.file.size)}
              </span>
              <button
                type="button"
                disabled={busy}
                onClick={() => setItems(list => list.filter(i => i.key !== it.key))}
                aria-label={t('homework.form.removeFile', { name: it.name })}
                className="flex size-7 shrink-0 items-center justify-center rounded-full text-slate-400 hover:bg-white hover:text-rose-600 disabled:opacity-50"
              >
                <X className="size-4" aria-hidden />
              </button>
            </li>
          ))}
        </ul>
      )}
      <input ref={picker} type="file" multiple accept={ACCEPT.join(',')} onChange={onPick} className="sr-only" tabIndex={-1} aria-hidden />
      <div className="flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between">
        <Button type="button" variant="outline" onClick={() => picker.current?.click()} disabled={busy || kept.length + items.length >= MAX_FILES}>
          <Paperclip className="size-4" aria-hidden />
          {t('homework.form.attach', { n: kept.length + items.length, max: MAX_FILES })}
        </Button>
        <Button type="submit" size="lg" disabled={busy}>
          {busy ? t('homework.form.sending') : resubmit ? t('homework.form.resend') : t('homework.form.send')}
        </Button>
      </div>
      <p className="text-[11px] text-slate-500">{t('homework.form.filesHint')}</p>
    </form>
  )
}

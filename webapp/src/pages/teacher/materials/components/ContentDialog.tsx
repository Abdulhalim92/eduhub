/* Содержимое материала курса (LRN-TCH-030, BR-065): ссылка https, конспект и один файл до 20 МБ. У своего курса — правка,
   у курса центра — просмотр. Версии не хранятся: сохранение заменяет прежнее содержимое. Файл загружается по
   предподписанной ссылке до сохранения; если сохранение не прошло, выбранный файл остаётся в форме для повтора. */
import { FileUp, X } from 'lucide-react'
import { useRef, useState, type ChangeEvent, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { isApiError } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { MaterialContent } from '@/global/components/MaterialContent'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { submitForm } from '@/lib/submit-form'
import { useConfirmMaterialUploadMutation, useEditProgramMutation, useRequestMaterialUploadMutation } from '../../api/teacherApi'
import type { CourseMaterial } from '../../api/types'
import { BODY_MAX, FILE_TYPES, URL_MAX, contentProblems, fileProblem } from '../../lib/materialContent'

const without = (o: Record<string, string>, key: string) => Object.fromEntries(Object.entries(o).filter(([k]) => k !== key))

type Props = { courseId: number; material: CourseMaterial; canEdit: boolean; onClose: () => void }

export function ContentDialog({ courseId, material, canEdit, onClose }: Props) {
  const { t } = useTranslation()
  const title = material.name
  if (!canEdit)
    return (
      <FormDialog open busy={false} onClose={onClose} title={title} text={t('teacher.materialContent.viewHint')}>
        <MaterialContent content={{ url: material.url ?? '', body: material.body ?? '', fileName: material.fileName ?? '', fileUrl: null }} />
      </FormDialog>
    )
  return <EditForm courseId={courseId} material={material} onClose={onClose} />
}

function EditForm({ courseId, material, onClose }: Omit<Props, 'canEdit'>) {
  const { t } = useTranslation()
  const [url, setUrl] = useState(material.url ?? '')
  const [body, setBody] = useState(material.body ?? '')
  // файл: текущий (fileName), новый (pick) или убран (removed)
  const [pick, setPick] = useState<File | null>(null)
  const [removed, setRemoved] = useState(false)
  const [uploaded, setUploaded] = useState<{ file: File; id: number } | null>(null)
  const [errors, setErrors] = useState<Record<string, string>>({})
  const [uploading, setUploading] = useState(false)
  const input = useRef<HTMLInputElement>(null)
  const [edit, { isLoading }] = useEditProgramMutation()
  const [requestUpload] = useRequestMaterialUploadMutation()
  const [confirmUpload] = useConfirmMaterialUploadMutation()
  const busy = isLoading || uploading
  const currentFile = removed ? '' : (material.fileName ?? '')

  const onFile = (e: ChangeEvent<HTMLInputElement>) => {
    const f = e.target.files?.[0]
    e.target.value = ''
    if (!f) return
    const p = fileProblem(f)
    if (p) return setErrors(er => ({ ...er, fileId: t(`teacher.materialContent.fileErrors.${p}`) }))
    setPick(f)
    setErrors(er => without(er, 'fileId'))
  }

  /** Загрузить выбранный файл (один раз на выбранный файл) и вернуть его id. */
  const upload = async (f: File): Promise<number> => {
    if (uploaded?.file === f) return uploaded.id
    setUploading(true)
    try {
      const { fileId, uploadUrl } = await requestUpload({ name: f.name, contentType: f.type, sizeBytes: f.size }).unwrap()
      // ссылка уже подписана: токен приложения хранилищу не передаётся
      const res = await fetch(uploadUrl, { method: 'PUT', body: f, headers: { 'Content-Type': f.type } })
      if (!res.ok) throw new Error(`upload ${res.status}`)
      await confirmUpload(fileId).unwrap()
      setUploaded({ file: f, id: fileId })
      return fileId
    } finally {
      setUploading(false)
    }
  }

  const submit = async (e: FormEvent) => {
    e.preventDefault()
    const p = contentProblems({ url, body })
    const local: Record<string, string> = {}
    if (p.url) local.url = t('teacher.materialContent.urlError', { max: URL_MAX })
    if (p.body) local.body = t('teacher.materialContent.bodyError', { max: BODY_MAX.toLocaleString('ru-RU') })
    setErrors(local)
    if (Object.keys(local).length > 0) return
    const ok = await submitForm(
      async () => {
        const patch: { url: string; body: string; fileId?: number } = { url: url.trim(), body: body.trim() }
        if (pick) patch.fileId = await upload(pick)
        else if (removed) patch.fileId = 0
        return edit({ id: courseId, method: 'PATCH', path: `materials/${material.id}`, body: patch }).unwrap()
      },
      err => {
        if (!isApiError(err) || Object.keys(err.fields).length === 0) return false
        setErrors(Object.fromEntries(Object.keys(err.fields).map(k => [k === 'sizeBytes' || k === 'contentType' ? 'fileId' : k, err.fields[k] || err.message])))
        return true
      },
      t('common.saveError'),
    )
    if (ok) {
      toast.success(t('teacher.materialContent.saved'))
      onClose()
    }
  }

  return (
    <FormDialog open busy={busy} onClose={onClose} title={material.name} text={t('teacher.materialContent.editHint')}>
      <form onSubmit={submit} className="flex flex-col gap-4" noValidate>
        <Field label={t('teacher.materialContent.url')} htmlFor="material-url" error={errors.url} hint={t('teacher.materialContent.urlHint')}>
          <input
            {...fieldAria('material-url', errors.url)}
            type="url"
            inputMode="url"
            placeholder="https://"
            value={url}
            maxLength={URL_MAX}
            onChange={e => {
              setUrl(e.target.value)
              setErrors(er => without(er, 'url'))
            }}
            className={inputClass(errors.url)}
          />
        </Field>
        <Field label={t('teacher.materialContent.file')} htmlFor="material-file" error={errors.fileId} hint={t('teacher.materialContent.fileHint')}>
          <div className="flex flex-col gap-2">
            {(pick || currentFile) && (
              <div className="flex items-center gap-2 rounded-xl bg-slate-50 px-3 py-2 text-sm text-heading">
                <span className="min-w-0 flex-1 truncate">{pick ? pick.name : currentFile}</span>
                <Button
                  type="button"
                  variant="ghost"
                  size="icon"
                  className="size-8 shrink-0 text-slate-500"
                  aria-label={t('teacher.materialContent.removeFile')}
                  onClick={() => {
                    if (pick) setPick(null)
                    else setRemoved(true)
                  }}
                >
                  <X className="size-4" aria-hidden />
                </Button>
              </div>
            )}
            <input ref={input} id="material-file" type="file" accept={FILE_TYPES.join(',')} className="sr-only" onChange={onFile} />
            <Button type="button" variant="outline" size="sm" className="self-start" onClick={() => input.current?.click()} disabled={busy}>
              <FileUp className="size-4" aria-hidden />
              {pick || currentFile ? t('teacher.materialContent.replaceFile') : t('teacher.materialContent.chooseFile')}
            </Button>
          </div>
        </Field>
        <Field label={t('teacher.materialContent.body')} htmlFor="material-body" error={errors.body}>
          <textarea
            {...fieldAria('material-body', errors.body)}
            value={body}
            rows={6}
            onChange={e => {
              setBody(e.target.value)
              setErrors(er => without(er, 'body'))
            }}
            className={inputClass(errors.body)}
          />
          <div className="mt-1 text-right text-[11px] text-slate-400">
            {body.trim().length.toLocaleString('ru-RU')} / {BODY_MAX.toLocaleString('ru-RU')}
          </div>
        </Field>
        <FormFooter busy={busy} onCancel={onClose} submit={t('teacher.courses.program.save')} busyLabel={uploading ? t('teacher.materialContent.uploading') : undefined} />
      </form>
    </FormDialog>
  )
}

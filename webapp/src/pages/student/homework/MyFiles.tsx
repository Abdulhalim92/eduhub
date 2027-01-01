/* Файлы своей сдачи: имя (у файла без имени — тип), размер и «Открыть» по временной ссылке сервера (BR-058).
   onRemove — при пересдаче файл можно убрать из новой сдачи. */
import { ExternalLink, FileText, X } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { fileKind } from '@/pages/learner/homework/lib'
import type { SubmissionFile } from '@/pages/learner/homework/types'
import { useMyHomeworkFileUrlMutation } from '../api/studentApi'
import { useFileSize } from './useFileSize'

type Props = { hid: number; files: SubmissionFile[]; disabled?: boolean; onRemove?: (id: number) => void }

export function MyFiles({ hid, files, disabled = false, onRemove }: Props) {
  const { t } = useTranslation()
  const size = useFileSize()
  const [fileUrl] = useMyHomeworkFileUrlMutation()

  const open = async (fid: number) => {
    // окно открываем сразу по нажатию: иначе браузер заблокирует его как всплывающее после ожидания ответа
    const win = window.open('', '_blank')
    try {
      const { url } = await fileUrl({ hid, fid }).unwrap()
      if (win) {
        win.opener = null
        win.location.href = url
      } else window.location.assign(url)
    } catch (e) {
      win?.close()
      toast.error(errorMessage(e, t('homework.fileError')))
    }
  }

  if (files.length === 0) return null
  return (
    <ul className="flex flex-col gap-1.5" aria-label={t('homework.form.files')}>
      {files.map(f => {
        const name = f.name || t('homework.unnamedFile', { kind: fileKind(f.contentType) })
        return (
          <li key={f.id} className="flex items-center gap-2 rounded-xl bg-slate-50 px-3 py-2 text-xs">
            <FileText className="size-4 shrink-0 text-brand" aria-hidden />
            <span className="min-w-0 flex-1 truncate font-semibold text-heading">{name}</span>
            <span className="shrink-0 text-slate-500">{size(f.sizeBytes)}</span>
            <button
              type="button"
              onClick={() => open(f.id)}
              aria-label={t('homework.openFile', { name })}
              className="flex size-7 shrink-0 items-center justify-center rounded-full text-slate-500 hover:bg-white hover:text-brand"
            >
              <ExternalLink className="size-4" aria-hidden />
            </button>
            {onRemove && (
              <button
                type="button"
                disabled={disabled}
                onClick={() => onRemove(f.id)}
                aria-label={t('homework.form.removeFile', { name })}
                className="flex size-7 shrink-0 items-center justify-center rounded-full text-slate-400 hover:bg-white hover:text-rose-600 disabled:opacity-50"
              >
                <X className="size-4" aria-hidden />
              </button>
            )}
          </li>
        )
      })}
    </ul>
  )
}

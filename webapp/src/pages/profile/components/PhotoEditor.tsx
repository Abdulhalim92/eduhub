/* Фото: круг с фото или инициалами, «Загрузить фото» / «Заменить», «Убрать». Неподходящий файл отклоняется до загрузки
   (тип и размер — как на сервере), ошибка показывается под фото. */
import { Camera, Trash2 } from 'lucide-react'
import { useId, useRef, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { errorMessage } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { PHOTO_TYPES, initials, photoProblem } from '../lib/photo'

type Props = {
  name: string
  url: string | null | undefined
  hint?: string
  onPick: (file: File) => Promise<unknown>
  onRemove?: () => Promise<unknown>
}

export function PhotoEditor({ name, url, hint, onPick, onRemove }: Props) {
  const { t } = useTranslation()
  const input = useRef<HTMLInputElement>(null)
  const errId = useId()
  const [busy, setBusy] = useState<'upload' | 'remove' | null>(null)
  const [error, setError] = useState('')

  const run = async (kind: 'upload' | 'remove', action: () => Promise<unknown>, fallback: string) => {
    setBusy(kind)
    setError('')
    try {
      await action()
    } catch (e) {
      setError(errorMessage(e, fallback))
    } finally {
      setBusy(null)
    }
  }

  const pick = (file: File | undefined) => {
    if (input.current) input.current.value = ''
    if (!file) return
    const problem = photoProblem(file)
    if (problem) return setError(t(`profile.photo.${problem}`))
    void run('upload', () => onPick(file), t('profile.photo.error'))
  }

  return (
    <div className="flex items-center gap-4">
      {url ? (
        <img src={url} alt={t('profile.photo.alt', { name })} className="size-20 shrink-0 rounded-full object-cover" />
      ) : (
        <span className="flex size-20 shrink-0 items-center justify-center rounded-full bg-brand-subtle text-xl font-bold text-brand" aria-hidden>
          {initials(name)}
        </span>
      )}
      <div className="flex min-w-0 flex-col gap-2">
        <div className="flex flex-wrap gap-2">
          <Button variant="outline" disabled={busy !== null} aria-describedby={error ? errId : undefined} onClick={() => input.current?.click()}>
            <Camera aria-hidden />
            {busy === 'upload' ? t('profile.photo.uploading') : url ? t('profile.photo.replace') : t('profile.photo.upload')}
          </Button>
          {url && onRemove && (
            <Button variant="ghost" className="text-rose-600" disabled={busy !== null} onClick={() => run('remove', onRemove, t('common.saveError'))}>
              <Trash2 aria-hidden />
              {busy === 'remove' ? t('common.saving') : t('profile.photo.remove')}
            </Button>
          )}
        </div>
        <input ref={input} type="file" accept={PHOTO_TYPES.join(',')} className="hidden" onChange={e => pick(e.target.files?.[0])} tabIndex={-1} aria-hidden />
        {error ? (
          <p id={errId} role="alert" className="text-xs text-rose-600">
            {error}
          </p>
        ) : (
          hint && <p className="text-[11px] text-slate-500">{hint}</p>
        )}
      </div>
    </div>
  )
}

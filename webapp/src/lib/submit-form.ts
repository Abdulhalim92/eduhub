/* Отправка формы диалога: ошибки полей сервера — под полями, остальные — тостом; диалог остаётся открытым. */
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'

/** Выполнить запрос формы: ошибки полей — под полями (onFieldErrors вернул true), остальные — тостом. Результат или undefined. */
export async function submitForm<T>(save: () => Promise<T>, onFieldErrors: (e: unknown) => boolean, fallback: string): Promise<T | undefined> {
  try {
    return await save()
  } catch (e) {
    if (!onFieldErrors(e)) toast.error(errorMessage(e, fallback))
    return undefined
  }
}

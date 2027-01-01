/* Фото профиля и ребёнка (Q-052): JPEG, PNG или WebP до 5 МБ; те же границы проверяет сервер. */
import type { Upload } from '../api/types'

export const PHOTO_TYPES = ['image/jpeg', 'image/png', 'image/webp'] as const
export const PHOTO_MAX_BYTES = 5 << 20
export const NAME_MAX = 100

export type PhotoProblem = 'type' | 'size' | null

export function photoProblem(file: File): PhotoProblem {
  if (!(PHOTO_TYPES as readonly string[]).includes(file.type)) return 'type'
  if (file.size <= 0 || file.size > PHOTO_MAX_BYTES) return 'size'
  return null
}

/** Загрузка: ссылка от сервера → PUT файла по предподписанной ссылке (токен приложения хранилищу не уходит) → подтверждение. */
export async function uploadPhoto<T>(file: File, request: (r: { contentType: string; sizeBytes: number }) => Promise<Upload>, confirm: (fileId: number) => Promise<T>) {
  const { fileId, uploadUrl } = await request({ contentType: file.type, sizeBytes: file.size })
  const res = await fetch(uploadUrl, { method: 'PUT', body: file, headers: { 'Content-Type': file.type } })
  if (!res.ok) throw new Error(`upload ${res.status}`)
  return confirm(fileId)
}

/** Инициалы для аватара без фото. */
export const initials = (name: string) =>
  name
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map(w => w[0]?.toUpperCase() ?? '')
    .join('') || '?'

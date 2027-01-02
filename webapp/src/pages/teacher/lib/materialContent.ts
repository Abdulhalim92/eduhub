/* Содержимое материала курса (BR-065): те же пределы, что проверяет сервер; клиентская проверка — только подсказка. */

export const URL_MAX = 2000
export const BODY_MAX = 20000
export const FILE_MAX_BYTES = 20 << 20

/** Типы файла материала, которые принимает сервер: документы, изображения, аудио, видео. */
export const FILE_TYPES = [
  'application/pdf',
  'application/msword',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'image/png',
  'image/jpeg',
  'audio/mpeg',
  'audio/mp4',
  'audio/x-m4a',
  'video/mp4',
]

export type ContentDraft = { url: string; body: string }

export function contentProblems(d: ContentDraft): Partial<Record<'url' | 'body', true>> {
  const out: Partial<Record<'url' | 'body', true>> = {}
  const url = d.url.trim()
  if (url && (url.length > URL_MAX || !/^https:\/\/[^\s/]+/i.test(url))) out.url = true
  if (d.body.trim().length > BODY_MAX) out.body = true
  return out
}

export type FileProblem = 'type' | 'size'
export function fileProblem(f: { type: string; size: number }): FileProblem | null {
  if (!FILE_TYPES.includes(f.type)) return 'type'
  if (f.size <= 0 || f.size > FILE_MAX_BYTES) return 'size'
  return null
}

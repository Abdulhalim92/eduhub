/* Содержимое материала курса (BR-065): ссылка, конспект и файл. Конспект — обычный текст (React экранирует его);
   ссылки открываются в новой вкладке и только по https — остальное не показывается ссылкой. */
import { ExternalLink, FileDown } from 'lucide-react'
import { useTranslation } from 'react-i18next'

export type MaterialContentData = { url: string; body: string; fileName: string; fileUrl: string | null }

const safeHref = (u: string | null | undefined) => (u && /^https:\/\//i.test(u) ? u : null)

export function MaterialContent({ content }: { content: MaterialContentData }) {
  const { t } = useTranslation()
  const link = safeHref(content.url)
  // ссылка на файл в локальном хранилище может быть http: пропускаем только http(s)
  const file = content.fileUrl && /^https?:\/\//i.test(content.fileUrl) ? content.fileUrl : null
  if (!link && !content.body && !content.fileName) return <p className="py-4 text-center text-sm text-slate-500">{t('materialContent.empty')}</p>
  return (
    <div className="flex flex-col gap-3">
      {link && (
        <a href={link} target="_blank" rel="noopener noreferrer" className="flex items-center gap-2 rounded-xl bg-slate-50 px-3 py-2.5 text-sm font-semibold text-brand hover:underline">
          <ExternalLink className="size-4 shrink-0" aria-hidden />
          <span className="min-w-0 truncate">{t('materialContent.openLink')}</span>
        </a>
      )}
      {content.fileName &&
        (file ? (
          <a href={file} target="_blank" rel="noopener noreferrer" className="flex items-center gap-2 rounded-xl bg-slate-50 px-3 py-2.5 text-sm font-semibold text-brand hover:underline">
            <FileDown className="size-4 shrink-0" aria-hidden />
            <span className="min-w-0 truncate">{content.fileName}</span>
          </a>
        ) : (
          <p className="flex items-center gap-2 rounded-xl bg-slate-50 px-3 py-2.5 text-sm text-slate-600">
            <FileDown className="size-4 shrink-0" aria-hidden />
            <span className="min-w-0 truncate">{content.fileName}</span>
          </p>
        ))}
      {content.body && (
        <div>
          <div className="mb-1 text-[11px] font-semibold text-slate-500">{t('materialContent.notes')}</div>
          <p className="whitespace-pre-wrap break-words rounded-xl bg-slate-50 px-3 py-2.5 text-sm leading-relaxed text-heading">{content.body}</p>
        </div>
      )}
    </div>
  )
}

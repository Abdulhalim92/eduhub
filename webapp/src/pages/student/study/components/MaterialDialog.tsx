/* Открытый материал ученика (BR-065): ссылка, конспект, файл. Скрытый или снятый с публикации — «Материал недоступен». */
import { useTranslation } from 'react-i18next'
import { isApiError } from '@/api/errors'
import { FormDialog } from '@/global/components/FormDialog'
import { MaterialContent } from '@/global/components/MaterialContent'
import { QueryError } from '@/global/components/QueryError'
import { useMyMaterialQuery } from '../../api/studentApi'

export function MaterialDialog({ id, name, onClose }: { id: number; name: string; onClose: () => void }) {
  const { t } = useTranslation()
  const q = useMyMaterialQuery(id)
  return (
    <FormDialog open busy={false} onClose={onClose} title={name}>
      {q.error ? (
        isApiError(q.error) && q.error.code === 'NOT_FOUND' ? (
          <p className="py-4 text-center text-sm text-slate-500">{t('student.materials.unavailable')}</p>
        ) : (
          <QueryError error={q.error} onRetry={() => q.refetch()} />
        )
      ) : !q.data ? (
        <div className="h-24 animate-pulse rounded-xl bg-slate-100" aria-busy />
      ) : (
        <MaterialContent content={q.data} />
      )}
    </FormDialog>
  )
}

/* Подсказка под названием: свободно ли оно (GET /centers/name-available). Пока ввод не устоялся — «Проверяем…». */
import { Check, Loader2, X } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { useDebounce } from '@/global/hooks/use-debounce'
import { useCheckCenterNameQuery } from '../api/centerNewApi'

export function NameStatus({ name, id }: { name: string; id: string }) {
  const { t } = useTranslation()
  const value = name.trim()
  const debounced = useDebounce(value, 400)
  const skip = debounced.length < 3
  const { data: available, isFetching, isError } = useCheckCenterNameQuery(debounced, { skip })
  if (value.length < 3 || isError) return null
  const pending = debounced !== value || isFetching || available === undefined
  return (
    <span id={id} role="status" className="flex items-center gap-1.5 text-[11px] font-medium">
      {pending ? (
        <span className="flex items-center gap-1.5 text-slate-400">
          <Loader2 className="size-3.5 animate-spin" aria-hidden />
          {t('centerNew.fields.nameChecking')}
        </span>
      ) : available ? (
        <span className="flex items-center gap-1.5 text-emerald-700">
          <Check className="size-3.5" aria-hidden />
          {t('centerNew.fields.nameFree')}
        </span>
      ) : (
        <span className="flex items-center gap-1.5 text-rose-600">
          <X className="size-3.5" aria-hidden />
          {t('centerNew.fields.nameTaken')}
        </span>
      )}
    </span>
  )
}

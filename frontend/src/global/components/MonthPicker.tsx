/* Выбор месяца (Ant Design DatePicker, picker="month"): значение — строка «YYYY-MM», пустая строка — месяц не выбран.
   Ввод с клавиатуры выключен: в поле попадает только месяц из календаря, неверная строка не уходит в адрес и на сервер. */
import { DatePicker } from 'antd'
import dayjs from 'dayjs'
import { useTranslation } from 'react-i18next'
import { isPeriod } from '@/lib/period'
import { AntdProvider } from './AntdProvider'

type Props = {
  value: string
  onChange: (period: string) => void
  id?: string
  disabled?: boolean
  /** Можно очистить (пустая строка — «за всё время»). */
  allowClear?: boolean
  error?: boolean
  /** large — в формах диалогов (высота как у полей ввода), middle — в панелях фильтров. */
  size?: 'middle' | 'large'
  className?: string
  'aria-label'?: string
  'aria-describedby'?: string
  'aria-invalid'?: boolean
}

export function MonthPicker({ value, onChange, id, disabled, allowClear = false, error, size = 'middle', className, ...aria }: Props) {
  const { t } = useTranslation()
  return (
    <AntdProvider>
      <DatePicker
        picker="month"
        id={id}
        value={isPeriod(value) ? dayjs(`${value}-01`) : null}
        onChange={d => onChange(d ? d.format('YYYY-MM') : '')}
        format="MMMM YYYY"
        inputReadOnly
        allowClear={allowClear}
        disabled={disabled}
        status={error ? 'error' : undefined}
        size={size}
        placeholder={t('common.pickMonth')}
        className={className}
        // внутри модального диалога Radix выключает события у всего вне окна — выпадающему календарю их возвращаем
        classNames={{ popup: { root: 'pointer-events-auto' } }}
        {...aria}
      />
    </AntdProvider>
  )
}

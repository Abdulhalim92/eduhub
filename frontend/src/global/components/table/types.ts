import type { ReactNode } from 'react'

/** Столбец таблицы: заголовок и как показать ячейку строки. */
export interface Column<T> {
  key: string
  /** Заголовок столбца; на телефоне — подпись значения в карточке. */
  header: string
  cell: (row: T) => ReactNode
  align?: 'left' | 'right' | 'center'
  /** Доп. классы ячейки (ширина, перенос). */
  className?: string
  /** Доп. классы заголовка (например, перенос длинного заголовка на две строки). */
  headerClassName?: string
  /**
   * Место в карточке на узком экране:
   * title — заголовок карточки (обычно название), hidden — не показывать, по умолчанию — «подпись: значение».
   */
  card?: 'title' | 'hidden'
}

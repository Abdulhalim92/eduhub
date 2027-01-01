/* Деньги на клиенте (BR-027). Сервер отдаёт сомони числом с двумя знаками; складывать и сравнивать суммы — только в дирамах
   (целые, ×100), иначе 0.1 + 0.2 даёт хвосты двоичной дроби. Итоги и правила считает сервер, клиент — только для показа и проверки ввода. */

/** Сомони → целые дирамы с математическим округлением. */
export const toDirams = (somoni: number) => Math.round(somoni * 100)

/** Дирамы → сомони числом с двумя знаками (для тела запроса). */
export const fromDirams = (dirams: number) => dirams / 100

/** Сумма в сомони без ошибок двоичной дроби: складывает в дирамах. */
export const sumMoney = (values: readonly number[]) => fromDirams(values.reduce((acc, v) => acc + toDirams(v), 0))

export type AmountError = 'empty' | 'format' | 'positive'

/** Разбор ввода суммы: запятая или точка, не больше двух знаков после запятой, пробелы между разрядами допустимы.
    «52,5» → 52.5; «52,555», «abc», «1.2.3» → ошибка формата. Ошибка — ключ для текста под полем. */
export function parseAmount(input: string): { value: number; error?: undefined } | { value?: undefined; error: AmountError } {
  const s = input.replace(/[\s\u00a0]/g, '').replace(',', '.')
  if (s === '') return { error: 'empty' }
  if (!/^\d+(\.\d{1,2})?$/.test(s)) return { error: 'format' }
  const value = fromDirams(toDirams(Number(s)))
  if (value <= 0) return { error: 'positive' }
  return { value }
}

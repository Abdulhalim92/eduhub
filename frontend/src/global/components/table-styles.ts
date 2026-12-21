/* Оформление таблиц-реестров: лёгкая шапка мелкими прописными буквами с линиями сверху и снизу,
   без вертикальных линий между столбцами — строка читается целиком; отступы у крайних столбцов (таблица на всю ширину карточки). */
export const dataTableClass = [
  'w-full text-left text-xs',
  '[&_td]:px-3 [&_th]:px-3 [&_td]:whitespace-nowrap [&_th]:whitespace-nowrap',
  '[&_thead_th]:border-y [&_thead_th]:border-slate-100 [&_thead_th]:bg-slate-50/70 [&_thead_th]:py-2.5',
  '[&_thead_th]:text-[11px] [&_thead_th]:font-semibold [&_thead_th]:tracking-wide [&_thead_th]:text-table-head-text [&_thead_th]:uppercase',
  '[&_td:first-child]:pl-6 [&_th:first-child]:pl-6 [&_td:last-child]:pr-6 [&_th:last-child]:pr-6',
].join(' ')

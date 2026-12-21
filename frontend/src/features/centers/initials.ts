/** Инициалы центра для аватара: первые буквы двух первых слов без кавычек («Центр Перспектива» → «ЦП»). */
export const centerInitials = (name: string) =>
  name
    .replace(/[«»"'“”„]/g, ' ')
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map(w => w[0]!.toUpperCase())
    .join('')

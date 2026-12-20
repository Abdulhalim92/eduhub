/* Подсказка логина администратора по названию центра: «Центр «Илм»» → «ilm.admin».
   Только предложение в поле — правила логина (4–32 символа, латиница, цифры, . - _) проверяет сервер. */

const LETTERS: Record<string, string> = {
  а: 'a', б: 'b', в: 'v', г: 'g', ғ: 'gh', д: 'd', е: 'e', ё: 'yo', ж: 'zh', з: 'z', и: 'i', ӣ: 'i', й: 'y', к: 'k', қ: 'q',
  л: 'l', м: 'm', н: 'n', о: 'o', п: 'p', р: 'r', с: 's', т: 't', у: 'u', ӯ: 'u', ф: 'f', х: 'kh', ҳ: 'h', ц: 'ts', ч: 'ch',
  ҷ: 'j', ш: 'sh', щ: 'sch', ъ: '', ы: 'y', ь: '', э: 'e', ю: 'yu', я: 'ya',
}

/** Общие слова, которые не различают центры («Учебный центр «Илм»» → «ilm»). */
const GENERIC = new Set(['центр', 'учебный', 'образовательный', 'курсы', 'маркази', 'марказ', 'таълимӣ', 'таълими', 'center', 'centre'])

const translit = (w: string) => [...w].map(ch => LETTERS[ch] ?? ch).join('')

export function loginFromName(name: string): string {
  const words = name
    .toLowerCase()
    .replace(/[«»"'“”„]/g, ' ')
    .split(/[^\p{L}\p{N}]+/u)
    .filter(Boolean)
  const meaningful = words.filter(w => !GENERIC.has(w))
  const base = (meaningful.length ? meaningful : words)
    .map(translit)
    .join('-')
    .replace(/[^a-z0-9-]/g, '')
    .replace(/-+/g, '-')
    .replace(/^-|-$/g, '')
    .slice(0, 26)
    .replace(/-$/, '')
  return base ? `${base}.admin` : ''
}

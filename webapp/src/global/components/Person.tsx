/* Человек в списке: кружок с инициалами и имя (пользователи, сотрудники, ученики группы). */

const initials = (name: string) =>
  name
    .split(/\s+/)
    .filter(Boolean)
    .map(w => w[0])
    .join('')
    .slice(0, 2)
    .toUpperCase()

export function Person({ name }: { name: string }) {
  return (
    <div className="flex items-center gap-3">
      <span className="flex size-8 shrink-0 items-center justify-center rounded-full bg-brand-light text-[11px] font-bold text-brand" aria-hidden>
        {initials(name)}
      </span>
      <span className="font-semibold text-heading">{name}</span>
    </div>
  )
}

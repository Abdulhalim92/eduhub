/* Пока загружается файл первого экрана (экраны грузятся отдельными файлами) — пустой фон вместо мигания разметки. */
export function LoadingScreen() {
  return <div className="min-h-dvh bg-slate-50" aria-busy="true" />
}

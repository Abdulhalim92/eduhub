import { inputClass } from '@/global/components/form-styles'
import { cn } from '@/lib/utils'

/** Поля страниц входа: 16 px на телефоне — iOS не увеличивает страницу при вводе. */
export const authInput = (error?: unknown) => cn(inputClass(error), 'text-base sm:text-sm')

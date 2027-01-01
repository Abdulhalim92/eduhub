/* Оплата месяца баллами (BR-036): предел — maxPoints начисления (уже кратен курсу и не больше активных баллов, лимита 50 % месяца
   и долга — считает сервер), шаг — coinRate (баллов за 1 сомони). Клиент проверяет то же для подсказки; решает сервер. */
import type { Charge } from '../types'

/** Предел оплаты: maxPoints, но не больше баланса (баланс мог измениться после загрузки начислений). */
export const payLimit = (charge: Charge, balance: number) => Math.max(0, Math.min(balance, charge.maxPoints ?? 0))

/** Шаг ввода: курс центра, не меньше 1. */
export const payStep = (charge: Charge) => Math.max(1, charge.coinRate ?? 1)

/** Подставляемое значение: предел, округлённый вниз до кратного шагу. */
export const suggestedPoints = (charge: Charge, balance: number) => {
  const step = payStep(charge)
  return Math.floor(payLimit(charge, balance) / step) * step
}

export type PointsProblem = 'invalid' | 'step' | 'overLimit' | null

/** Ошибка ввода для подсказки под полем. */
export function pointsProblem(n: number, charge: Charge, balance: number): PointsProblem {
  if (!Number.isInteger(n) || n < 1) return 'invalid'
  if (n % payStep(charge) !== 0) return 'step'
  if (n > payLimit(charge, balance)) return 'overLimit'
  return null
}

/** Сколько сомони закроют n баллов (n кратно курсу — целые сомони; иначе с дирамами, округление вниз). */
export const pointsToSomoni = (n: number, charge: Charge) => Math.floor((n * 100) / payStep(charge)) / 100

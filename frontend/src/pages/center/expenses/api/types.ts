/* «Расходы и прибыль» (CTR-FIN-080). Ответы сервера — backend/internal/modules/cashier (expenses.go, report.go). Суммы — целые сомони. */

export interface Expense {
  id: number
  /** rent, salary, utilities, ads, inventory, tax, other */
  category: string
  amount: number
  note: string
  spentOn: string
  recurringId?: number
  /** active — действует, reversed — сторнирован (удалять нельзя, BR-010). */
  status: 'active' | 'reversed'
  reversalReason?: string
  reversedAt?: string
}

export interface Recurring {
  id: number
  category: string
  amount: number
  note: string
  active: boolean
}

export interface ProfitReport {
  period: string
  moneyReceived: number
  /** Баллы как скидка на кассовый платёж и оплата месяца баллами. */
  pointsUsed: number
  pointsPaid: number
  discounts: number
  byMethod: Record<string, number>
  expensesDirect: number
  salary: number
  expensesTotal: number
  profit: number
  /** Принято, но ещё не сверено; сверено тем же, кто принял (BR-040). */
  unreconciled: number
  selfReconciled: number
  reversals: { paymentId: number; receiptNo: string; amount: number; reason: string; reversedAt?: string }[]
}

export interface ExpenseInput {
  category: string
  amount: number
  note: string
  spentOn: string
}

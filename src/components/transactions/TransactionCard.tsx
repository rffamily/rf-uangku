import { Layers, Pencil, RefreshCw, Trash2 } from 'lucide-react'
import { EntityIcon } from '../ui/EntityIcon'
import { defaultCategoryIconKey } from '../../lib/icons'
import type { TransactionWithRefs } from '../../types'
import { formatDate } from '../../lib/dates'
import { formatSignedRupiah } from '../../lib/format'
import { cn } from '../../lib/utils'
import { Badge } from '../ui/Badge'
import { ReceiptButton } from './ReceiptViewer'

interface TransactionCardProps {
  transaction: TransactionWithRefs
  onEdit: (transaction: TransactionWithRefs) => void
  onDelete: (transaction: TransactionWithRefs) => void
}

export function TransactionCard({ transaction, onEdit, onDelete }: TransactionCardProps) {
  const isIncome = transaction.type === 'income'

  return (
    <div className={cn('rounded-xl glass p-3.5', isIncome ? 'tint-emerald' : 'tint-rose')}>
      <div className="flex items-start gap-3">
        <EntityIcon
          icon={transaction.categoryIcon}
          fallback={defaultCategoryIconKey(transaction.categoryName, transaction.type)}
          color={transaction.categoryColor}
          className="mt-0.5"
        />
        <div className="min-w-0 flex-1">
          <div className="flex items-start justify-between gap-2">
            <div className="min-w-0">
              <p className="truncate text-sm font-semibold text-slate-800 dark:text-slate-100">
                {transaction.note || transaction.categoryName}
              </p>
              <p className="mt-0.5 truncate text-[11px] text-slate-500 dark:text-slate-400">
                {transaction.categoryName} · {transaction.accountName}
              </p>
            </div>
            <p
              className={cn(
                'shrink-0 rounded-lg px-2 py-0.5 text-sm font-bold',
                isIncome
                  ? 'bg-emerald-100 text-emerald-800 dark:bg-emerald-950/70 dark:text-emerald-200'
                  : 'bg-rose-100 text-rose-800 dark:bg-rose-950/70 dark:text-rose-200',
              )}
            >
              {formatSignedRupiah(transaction.amount, transaction.type)}
            </p>
          </div>
          {transaction.tags && transaction.tags.length > 0 && (
            <div className="mt-1.5 flex flex-wrap gap-1">
              {transaction.tags.map((tag) => (
                <span
                  key={tag}
                  className="rounded-md bg-emerald-50 px-1.5 py-0.5 text-[11px] font-semibold text-emerald-700 dark:bg-emerald-950/60 dark:text-emerald-300"
                >
                  #{tag}
                </span>
              ))}
            </div>
          )}
          <div className="mt-2 flex items-center justify-between gap-2">
            <div className="flex flex-wrap items-center gap-2">
              <span className="text-[11px] font-medium text-slate-500 dark:text-slate-400">
                {formatDate(transaction.occurredAt, 'dd MMM yyyy')}
              </span>
              <Badge variant={isIncome ? 'income' : 'expense'}>
                {isIncome ? 'Masuk' : 'Keluar'}
              </Badge>
              {transaction.recurringId && (
                <Badge variant="neutral">
                  <RefreshCw className="h-3 w-3" />
                  Otomatis
                </Badge>
              )}
              {transaction.splitGroupId && (
                <Badge variant="neutral">
                  <Layers className="h-3 w-3" />
                  Split
                </Badge>
              )}
              {transaction.receiptId && <ReceiptButton receiptId={transaction.receiptId} />}
            </div>
            <div className="flex gap-0.5">
              <button
                type="button"
                onClick={() => onEdit(transaction)}
                className="rounded-lg p-1.5 text-slate-500 dark:text-slate-400 transition hover:bg-slate-100 hover:text-slate-700 dark:hover:bg-slate-800 dark:hover:text-slate-200"
                aria-label="Edit transaksi"
              >
                <Pencil className="h-4 w-4" />
              </button>
              <button
                type="button"
                onClick={() => onDelete(transaction)}
                className="rounded-lg p-1.5 text-slate-500 dark:text-slate-400 transition hover:bg-rose-50 hover:text-rose-600 dark:hover:bg-rose-950/50 dark:hover:text-rose-400"
                aria-label="Hapus transaksi"
              >
                <Trash2 className="h-4 w-4" />
              </button>
            </div>
          </div>
        </div>
      </div>
    </div>
  )
}

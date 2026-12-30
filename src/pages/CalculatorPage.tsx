import { useState } from 'react'
import { Calculator } from 'lucide-react'
import { CalculatorPad } from '../components/ui/CalculatorPad'
import { formatCalcResult } from '../lib/calc'

interface HistoryItem {
  expression: string
  result: number
}

export function CalculatorPage() {
  const [history, setHistory] = useState<HistoryItem[]>([])

  return (
    <div className="mx-auto max-w-md space-y-4">
      <section className="rounded-2xl glass p-4 sm:p-5">
        <div className="mb-3 flex items-center gap-2">
          <Calculator className="h-5 w-5 text-emerald-600 dark:text-emerald-400" />
          <h2 className="font-bold text-slate-900 dark:text-slate-100">Kalkulator</h2>
        </div>
        <CalculatorPad
          onResult={(expression, result) => setHistory((items) => [{ expression, result }, ...items].slice(0, 8))}
        />
      </section>
      {history.length > 0 && (
        <section className="rounded-2xl glass p-4 sm:p-5">
          <h3 className="mb-2 text-sm font-bold text-slate-900 dark:text-slate-100">Riwayat</h3>
          <ul className="space-y-1.5 text-sm">
            {history.map((item, index) => (
              <li key={`${item.expression}-${index}`} className="flex justify-between gap-3 tabular-nums">
                <span className="truncate text-slate-500 dark:text-slate-400">{item.expression}</span>
                <span className="font-semibold text-slate-900 dark:text-slate-100">= {formatCalcResult(item.result)}</span>
              </li>
            ))}
          </ul>
        </section>
      )}
    </div>
  )
}

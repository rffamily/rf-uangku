import { useId, useState } from 'react'
import { Calculator } from 'lucide-react'
import { cn } from '../../lib/utils'
import { formatNumberInput, parseNumberInput } from '../../lib/format'
import { CalculatorPad } from './CalculatorPad'
import { Modal } from './Modal'

interface CurrencyInputProps {
  label?: string
  value: string
  onChange: (value: string) => void
  error?: string
  autoFocus?: boolean
}

export function CurrencyInput({
  label = 'Nominal',
  value,
  onChange,
  error,
  autoFocus,
}: CurrencyInputProps) {
  const generatedId = useId()
  const [calcOpen, setCalcOpen] = useState(false)
  return (
    <div className="space-y-1.5">
      <label
        htmlFor={generatedId}
        className="block text-sm font-medium text-slate-700 dark:text-slate-300"
      >
        {label}
      </label>
      <div className="relative">
        <span className="absolute inset-y-0 left-3 flex items-center text-sm font-semibold text-slate-500 dark:text-slate-400">
          Rp
        </span>
        <input
          id={generatedId}
          inputMode="numeric"
          autoFocus={autoFocus}
          value={value}
          onChange={(event) => onChange(formatNumberInput(event.target.value))}
          placeholder="0"
          className={cn(
            'h-14 w-full rounded-xl border border-slate-200 bg-white/60 pl-11 pr-12 text-2xl font-bold tracking-tight text-slate-900 shadow-sm outline-none transition placeholder:text-slate-500 focus:border-emerald-600 focus:ring-2 focus:ring-emerald-600/50 dark:focus:border-emerald-400 dark:focus:ring-emerald-400/50 dark:border-slate-700 dark:bg-slate-950 dark:text-slate-100 dark:placeholder:text-slate-600',
            error && 'border-rose-500 focus:border-rose-500 focus:ring-rose-500/20',
          )}
        />
        <button
          type="button"
          onClick={() => setCalcOpen(true)}
          className="absolute inset-y-0 right-2 my-auto flex h-10 w-10 items-center justify-center rounded-lg text-slate-500 dark:text-slate-400 transition hover:bg-slate-100 hover:text-emerald-600 dark:hover:bg-slate-800"
          aria-label="Buka kalkulator"
          title="Kalkulator"
        >
          <Calculator className="h-5 w-5" />
        </button>
      </div>
      <Modal open={calcOpen} onClose={() => setCalcOpen(false)} title="Kalkulator" size="sm">
        <CalculatorPad
          initial={parseNumberInput(value) > 0 ? String(parseNumberInput(value)) : ''}
          useLabel="Pakai hasil"
          onUse={(result) => {
            onChange(formatNumberInput(String(result)))
            setCalcOpen(false)
          }}
        />
      </Modal>
      {error && <p className="text-xs text-rose-600 dark:text-rose-400">{error}</p>}
    </div>
  )
}

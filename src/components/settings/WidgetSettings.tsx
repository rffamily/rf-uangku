import { useEffect, useState } from 'react'
import { EyeOff } from 'lucide-react'
import { getWidgetHidden, setWidgetHidden } from '../../lib/nativeWidget'
import { errorMessage } from '../../lib/utils'
import { useToast } from '../../contexts/ToastContext'

/** Pengaturan widget layar utama (hanya di aplikasi native). */
export function WidgetSettings() {
  const { toast } = useToast()
  const [hidden, setHidden] = useState(false)

  useEffect(() => {
    const refresh = () => void getWidgetHidden().then(setHidden)
    refresh()
    document.addEventListener('visibilitychange', refresh)
    return () => document.removeEventListener('visibilitychange', refresh)
  }, [])

  async function toggle(next: boolean) {
    setHidden(next)
    try {
      await setWidgetHidden(next)
    } catch (caught) {
      setHidden(!next)
      toast(errorMessage(caught), 'error')
    }
  }

  return (
    <div className="space-y-3">
      <label className="flex cursor-pointer items-center justify-between gap-3">
        <span className="flex items-center gap-2 text-sm font-medium text-slate-700 dark:text-slate-300">
          <EyeOff className="h-4 w-4" />
          Sembunyikan saldo di widget
        </span>
        <input
          type="checkbox"
          checked={hidden}
          onChange={(event) => void toggle(event.target.checked)}
          className="h-5 w-5 rounded border-slate-300 text-emerald-700 dark:text-emerald-400 focus:ring-emerald-500"
        />
      </label>
      <p className="text-xs text-slate-500 dark:text-slate-400">
        Tambahkan lewat tekan lama layar utama → Widget → RF Uangku. Widget bisa diperbesar atau diperkecil.
      </p>
    </div>
  )
}

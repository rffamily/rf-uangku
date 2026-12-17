import { useEffect } from 'react'
import { useNavigate } from 'react-router-dom'
import { useToast } from '../../contexts/ToastContext'
import { NATIVE_REVIEW_LINK, extractNativeUrl, nativePlugin } from '../../lib/native'
import { getPendingNotifs, syncBankNotifications } from '../../lib/nativeBankNotif'

interface AppPlugin {
  addListener(eventName: string, handler: (event: unknown) => void): unknown
  getLaunchUrl?(): Promise<unknown>
}

/** Aplikasi native: menarik notifikasi bank/e-wallet saat aplikasi dibuka dan memberi tahu bila ada transaksi terdeteksi. */
export function NativeBankSync() {
  const { toast } = useToast()
  const navigate = useNavigate()

  useEffect(() => {
    let running = false
    async function run() {
      if (running) return
      running = true
      try {
        const added = await syncBankNotifications()
        if (added > 0) {
          const first = (await getPendingNotifs())[0]
          toast(`${added} transaksi terdeteksi dari notifikasi bank/e-wallet.`, 'info', {
            action: first ? { label: 'Tinjau', onClick: () => navigate(`/transactions?notif=${encodeURIComponent(first.id)}`) } : undefined,
          })
        }
      } catch {
        // Pembacaan notifikasi bersifat tambahan; kegagalan tidak mengganggu aplikasi.
      } finally {
        running = false
      }
    }
    void run()
    const onVisible = () => {
      if (document.visibilityState === 'visible') void run()
    }
    document.addEventListener('visibilitychange', onVisible)
    return () => document.removeEventListener('visibilitychange', onVisible)
  }, [toast, navigate])

  // Mengetuk pengingat "transaksi bank menunggu dicatat" langsung membuka peninjauan transaksi pertama.
  useEffect(() => {
    const app = nativePlugin<AppPlugin>('App')
    if (!app) return
    const open = (value: unknown) => {
      if (!extractNativeUrl(value, NATIVE_REVIEW_LINK)) return
      void (async () => {
        try {
          await syncBankNotifications()
          const first = (await getPendingNotifs())[0]
          if (first) navigate(`/transactions?notif=${encodeURIComponent(first.id)}`)
          else toast('Tidak ada transaksi bank yang menunggu ditinjau.', 'info')
        } catch {
          // Gagal membuka peninjauan tidak mengganggu aplikasi.
        }
      })()
    }
    try {
      app.addListener('appUrlOpen', open)
      void app.getLaunchUrl?.().then(open).catch(() => undefined)
    } catch {
      // Tanpa listener, pengingat tetap membuka aplikasi.
    }
  }, [toast, navigate])

  return null
}

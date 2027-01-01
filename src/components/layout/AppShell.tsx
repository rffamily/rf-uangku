import { Suspense, useEffect, useState } from 'react'
import { Link, Outlet, useLocation } from 'react-router-dom'
import { Plus } from 'lucide-react'
import { Sidebar } from './Sidebar'
import { BottomNav } from './BottomNav'
import { Topbar } from './Topbar'
import { sectionOf } from './nav'
import { PageLoader } from '../ui/PageLoader'
import { OfflineBanner } from '../pwa/OfflineBanner'
import { useRecurringRunner } from '../../hooks/useRecurringRunner'
import { useBudgetAlerts } from '../../hooks/useBudgetAlerts'
import { useBillReminders } from '../../hooks/useBillReminders'
import { useDailyReminder } from '../../hooks/useDailyReminder'
import { NativeWidgetSync } from './NativeWidgetSync'
import { NativeBankSync } from './NativeBankSync'
import { NativeUpdateCheck } from './NativeUpdateCheck'
import { isNativeApp } from '../../lib/native'
import { startAutoSync } from '../../lib/sync/controller'
import { purgeExpiredTrash } from '../../db/transactions'

export function AppShell() {
  const { pathname } = useLocation()
  // Tombol tambah mengambang menepi saat menggulir ke bawah (tidak menutupi nominal dan tombol ubah), muncul lagi saat menggulir ke atas.
  const [fabHidden, setFabHidden] = useState(false)
  useRecurringRunner()
  useBudgetAlerts()
  useBillReminders()
  useDailyReminder()
  // Aksen latar mengikuti bagian yang sedang dibuka (lihat --accent di index.css).
  useEffect(() => {
    document.documentElement.dataset.section = sectionOf(pathname)
  }, [pathname])
  useEffect(() => {
    let lastY = window.scrollY
    function onScroll() {
      const y = window.scrollY
      if (y < 80) setFabHidden(false)
      else if (y > lastY + 8) setFabHidden(true)
      else if (y < lastY - 8) setFabHidden(false)
      lastY = y
    }
    window.addEventListener('scroll', onScroll, { passive: true })
    return () => window.removeEventListener('scroll', onScroll)
  }, [])
  useEffect(() => {
    void startAutoSync()
    void purgeExpiredTrash().catch(() => undefined)
  }, [])

  return (
    <div className="min-h-dvh">
      <Sidebar />
      <div className="lg:pl-64">
        <Topbar />
        <main className="mx-auto w-full max-w-6xl px-4 pb-36 pt-4 sm:px-6 lg:pb-10 lg:pt-6">
          <Suspense fallback={<PageLoader />}>
            <Outlet />
          </Suspense>
        </main>
      </div>

      <Link
        to="/transactions?new=1"
        className={`fixed bottom-[calc(6.25rem+max(env(safe-area-inset-bottom),var(--inset-bottom)))] right-4 z-40 flex h-14 w-14 items-center justify-center rounded-full fab-accent ring-1 ring-white/50 transition duration-200 active:scale-95 lg:hidden ${
          fabHidden ? 'pointer-events-none translate-y-6 opacity-0' : ''
        }`}
        tabIndex={fabHidden ? -1 : undefined}
        aria-hidden={fabHidden || undefined}
        aria-label="Tambah transaksi"
      >
        <Plus className="h-7 w-7" />
      </Link>

      {isNativeApp() && <NativeWidgetSync />}
      {isNativeApp() && <NativeBankSync />}
      {isNativeApp() && <NativeUpdateCheck />}
      <BottomNav />
      <OfflineBanner />
    </div>
  )
}

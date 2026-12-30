import {
  ArrowLeftRight,
  FileText,
  LayoutDashboard,
  Settings,
  Target,
  type LucideIcon,
} from 'lucide-react'
import type { SectionTone } from './navTone'

export interface NavItem {
  to: string
  label: string
  shortLabel: string
  icon: LucideIcon
  tone: SectionTone
  /** Nilai data-section pada <html>, memilih warna aksen latar. */
  section: string
}

export const NAV_ITEMS: NavItem[] = [
  { to: '/dashboard', label: 'Dashboard', shortLabel: 'Dashboard', icon: LayoutDashboard, tone: 'emerald', section: 'dashboard' },
  { to: '/transactions', label: 'Transaksi', shortLabel: 'Transaksi', icon: ArrowLeftRight, tone: 'sky', section: 'transactions' },
  { to: '/planning', label: 'Rencana', shortLabel: 'Rencana', icon: Target, tone: 'violet', section: 'planning' },
  { to: '/reports', label: 'Laporan', shortLabel: 'Laporan', icon: FileText, tone: 'amber', section: 'reports' },
  { to: '/settings', label: 'Pengaturan', shortLabel: 'Atur', icon: Settings, tone: 'teal', section: 'settings' },
]

export function pageTitle(pathname: string): string {
  if (pathname.startsWith('/transactions')) return 'Transaksi'
  if (pathname.startsWith('/planning')) return 'Rencana'
  if (pathname.startsWith('/reports')) return 'Laporan'
  if (pathname.startsWith('/settings')) return 'Pengaturan'
  if (pathname.startsWith('/calculator')) return 'Kalkulator'
  return 'Dashboard'
}

/** Bagian aplikasi untuk sebuah alamat; dipakai mengganti warna aksen latar. */
export function sectionOf(pathname: string): string {
  const hit = NAV_ITEMS.find((item) => pathname.startsWith(item.to))
  return hit ? hit.section : 'dashboard'
}

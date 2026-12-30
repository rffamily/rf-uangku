/** Warna bagian aplikasi: satu warna tetap per menu, dipakai di navigasi dan aksen latar halaman. */
export type SectionTone = 'emerald' | 'sky' | 'violet' | 'amber' | 'teal'

/** Kelas ditulis utuh supaya terdeteksi Tailwind. */
export const SECTION_ACTIVE: Record<SectionTone, string> = {
  emerald: 'bg-emerald-500/20 text-emerald-800 dark:bg-emerald-400/20 dark:text-emerald-200',
  sky: 'bg-sky-500/20 text-sky-800 dark:bg-sky-400/20 dark:text-sky-200',
  violet: 'bg-violet-500/20 text-violet-800 dark:bg-violet-400/20 dark:text-violet-200',
  amber: 'bg-amber-500/25 text-amber-900 dark:bg-amber-400/20 dark:text-amber-200',
  teal: 'bg-teal-500/20 text-teal-800 dark:bg-teal-400/20 dark:text-teal-200',
}

/** Warna ikon saat menu tidak aktif: ikon berwarna, label tetap abu-abu tua. */
export const SECTION_ICON: Record<SectionTone, string> = {
  emerald: 'text-emerald-600 dark:text-emerald-400',
  sky: 'text-sky-600 dark:text-sky-400',
  violet: 'text-violet-600 dark:text-violet-400',
  amber: 'text-amber-600 dark:text-amber-400',
  teal: 'text-teal-600 dark:text-teal-400',
}

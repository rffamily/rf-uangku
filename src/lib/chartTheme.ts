import type { CSSProperties } from 'react'

/** Gaya tooltip grafik yang sama di semua grafik; mengikuti tema terang/gelap. */
export function chartTooltipStyle(isDark: boolean): CSSProperties {
  return {
    borderRadius: 12,
    border: `1px solid ${isDark ? '#1e293b' : '#e2e8f0'}`,
    background: isDark ? '#0f172a' : '#ffffff',
    color: isDark ? '#f1f5f9' : '#0f172a',
    fontSize: 12,
    boxShadow: '0 10px 25px rgba(15,23,42,0.12)',
  }
}

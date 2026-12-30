export const APP_NAME = 'RF Uangku'
export const APP_VERSION = '1.3.1'
export const APP_TAGLINE = 'Kelola uang, tenang hidupmu.'

export const DEFAULT_PROFILE_NAME = 'RF'
export const PROFILE_NAME_MAX_LENGTH = 40

export const DEFAULT_GROQ_MODEL = 'llama-3.3-70b-versatile'
/** Model Groq yang bisa membaca gambar (untuk baca struk). Bisa diganti di Pengaturan > AI > Lanjutan. */
export const DEFAULT_GROQ_VISION_MODEL = 'meta-llama/llama-4-scout-17b-16e-instruct'

export const GROQ_MODELS = [
  'llama-3.3-70b-versatile',
  'llama-3.1-8b-instant',
  'openai/gpt-oss-20b',
  'openai/gpt-oss-120b',
]

export const CHART_COLORS = {
  income: '#10b981',
  expense: '#f43f5e',
  net: '#0ea5e9',
  gridLight: '#e2e8f0',
  gridDark: '#1e293b',
  textLight: '#64748b',
  textDark: '#94a3b8',
}

export const STORAGE_KEYS = {
  theme: 'rf-uangku:theme',
  installDismissed: 'rf-uangku:install-dismissed',
  biometric: 'rf-uangku:biometric',
} as const

/** Budget lama (tanpa bulan mulai) dianggap berlaku sejak awal. */
export const BUDGET_LEGACY_MONTH = '0000-00'

export const GOAL_COLORS = ['#10b981', '#0ea5e9', '#6366f1', '#f59e0b', '#f43f5e', '#8b5cf6']

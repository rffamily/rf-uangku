import { useEffect, useRef, useState, type ReactNode } from 'react'
import { useLocation } from 'react-router-dom'
import {
  AlertTriangle,
  BellRing,
  Camera,
  CheckCircle2,
  Cloud,
  DatabaseBackup,
  Download,
  ExternalLink,
  Eye,
  EyeOff,
  FileSpreadsheet,
  Fingerprint,
  HardDrive,
  Info,
  KeyRound,
  Lock,
  MessageSquare,
  Monitor,
  Moon,
  Palette,
  RefreshCw,
  Save,
  Search,
  ShieldCheck,
  Smartphone,
  Sun,
  Tag,
  TestTube2,
  Trash2,
  Upload,
  UserRound,
  WifiOff,
} from 'lucide-react'
import type { BackupData, ThemeMode } from '../types'
import { db, setSetting } from '../db/db'
import {
  buildBackup,
  downloadCsv,
  downloadJson,
  restoreBackup,
  toCsv,
  validateBackup,
} from '../db/backup'
import { resetMasterData } from '../db/seed'
import { useAccounts, useAllAccounts } from '../hooks/useAccounts'
import { useCategories, useAllCategories } from '../hooks/useCategories'
import { useInstallPrompt } from '../hooks/useInstallPrompt'
import { useProfile } from '../hooks/useProfile'
import { useSetting } from '../hooks/useSetting'
import { useTransactions } from '../hooks/useTransactions'
import { useLock } from '../contexts/LockContext'
import {
  decryptBackup,
  encryptBackup,
  isEncryptedBackup,
  type EncryptedBackup,
} from '../lib/backupCrypto'
import { BackupPasswordDialog } from '../components/settings/BackupPasswordDialog'
import { useTheme } from '../contexts/ThemeContext'
import { useToast } from '../contexts/ToastContext'
import { listGroqChatModels, testGroq, type GroqModelInfo } from '../lib/groq'
import { isValidPin } from '../lib/pin'
import { formatDateTime, todayISO } from '../lib/dates'
import { cn, errorMessage } from '../lib/utils'
import {
  APP_VERSION,
  DEFAULT_GROQ_MODEL,
  DEFAULT_GROQ_VISION_MODEL,
  GROQ_MODELS,
  PROFILE_NAME_MAX_LENGTH,
} from '../lib/constants'
import { profileInitials, processProfilePhoto } from '../lib/profile'
import { Button } from '../components/ui/Button'
import { ConfirmDialog } from '../components/ui/ConfirmDialog'
import { Collapsible } from '../components/ui/Collapsible'
import { Input } from '../components/ui/Input'
import { Modal } from '../components/ui/Modal'
import { MasterDataSection } from '../components/settings/MasterDataSection'
import { BudgetAlertSettings } from '../components/settings/BudgetAlertSettings'
import { WidgetSettings } from '../components/settings/WidgetSettings'
import { BankNotifSettings } from '../components/settings/BankNotifSettings'
import { NativeUpdateRow } from '../components/settings/NativeUpdateRow'
import { isNativeApp } from '../lib/native'
import { SyncSection } from '../components/settings/SyncSection'
import { SettingsShell, type SettingsGroup } from '../components/settings/SettingsShell'

export function SettingsPage() {
  const location = useLocation()
  const { toast } = useToast()
  const { theme, setTheme } = useTheme()
  const {
    hasPinConfigured,
    lock,
    changePin,
    biometricEnabled,
    biometricSupported,
    setupBiometric,
    disableBiometric,
  } = useLock()
  const { canInstall, installed, promptInstall } = useInstallPrompt()
  const transactions = useTransactions()
  const accounts = useAccounts()
  const categories = useCategories()
  // CSV should still resolve archived master data used by older transactions.
  const allAccounts = useAllAccounts()
  const allCategories = useAllCategories()

  const groqKey = useSetting<string>('groqKey', '')
  const groqModel = useSetting<string>('groqModel', DEFAULT_GROQ_MODEL)
  const groqVisionModel = useSetting<string>('groqVisionModel', DEFAULT_GROQ_VISION_MODEL)
  const lastBackupAt = useSetting<string>('lastBackupAt', '')
  const { name: profileName, photo: profilePhoto } = useProfile()

  const [profileNameInput, setProfileNameInput] = useState(profileName)
  const [profilePhotoInput, setProfilePhotoInput] = useState(profilePhoto)
  const [profileError, setProfileError] = useState('')
  const [profileSaving, setProfileSaving] = useState(false)
  const [photoProcessing, setPhotoProcessing] = useState(false)
  const profilePhotoInputRef = useRef<HTMLInputElement>(null)

  const [keyInput, setKeyInput] = useState(groqKey)
  const [modelInput, setModelInput] = useState(groqModel)
  const [visionInput, setVisionInput] = useState(groqVisionModel)
  const [showKey, setShowKey] = useState(false)
  const [savingAi, setSavingAi] = useState(false)
  const [testing, setTesting] = useState(false)
  const [testResult, setTestResult] = useState('')
  const [testError, setTestError] = useState('')
  const [models, setModels] = useState<GroqModelInfo[]>([])
  const [modelsLoading, setModelsLoading] = useState(false)
  const [modelsError, setModelsError] = useState('')
  const [modelsFetchedAt, setModelsFetchedAt] = useState('')
  const [modelFilter, setModelFilter] = useState('')

  const [pinModalOpen, setPinModalOpen] = useState(false)
  const [currentPin, setCurrentPin] = useState('')
  const [newPin, setNewPin] = useState('')
  const [confirmNewPin, setConfirmNewPin] = useState('')
  const [pinError, setPinError] = useState('')
  const [pinSaving, setPinSaving] = useState(false)
  const [biometricSaving, setBiometricSaving] = useState(false)

  const lastBackupDate = lastBackupAt ? new Date(lastBackupAt) : null
  const lastBackupLabel =
    lastBackupDate && !Number.isNaN(lastBackupDate.getTime())
      ? formatDateTime(lastBackupDate)
      : 'Belum pernah'

  const [pendingRestore, setPendingRestore] = useState<BackupData | null>(null)
  const [restoring, setRestoring] = useState(false)
  const [encryptDialogOpen, setEncryptDialogOpen] = useState(false)
  const [pendingEncrypted, setPendingEncrypted] = useState<EncryptedBackup | null>(null)
  const [confirmClearTx, setConfirmClearTx] = useState(false)
  const [confirmReset, setConfirmReset] = useState(false)
  const [confirmRemoveKey, setConfirmRemoveKey] = useState(false)
  const fileInputRef = useRef<HTMLInputElement>(null)

  useEffect(() => setKeyInput(groqKey), [groqKey])
  useEffect(() => setModelInput(groqModel), [groqModel])
  useEffect(() => setVisionInput(groqVisionModel), [groqVisionModel])
  useEffect(() => setProfileNameInput(profileName), [profileName])
  useEffect(() => setProfilePhotoInput(profilePhoto), [profilePhoto])

  async function handleProfilePhotoChange(event: React.ChangeEvent<HTMLInputElement>) {
    const file = event.target.files?.[0]
    event.target.value = ''
    if (!file) return

    setProfileError('')
    setPhotoProcessing(true)
    try {
      const photo = await processProfilePhoto(file)
      setProfilePhotoInput(photo)
      toast('Foto siap disimpan. Tekan Simpan profil.')
    } catch (caught) {
      toast(errorMessage(caught), 'error')
    } finally {
      setPhotoProcessing(false)
    }
  }

  async function saveProfile() {
    const name = profileNameInput.trim()
    if (!name) {
      setProfileError('Nama profil tidak boleh kosong.')
      return
    }
    if (name.length > PROFILE_NAME_MAX_LENGTH) {
      setProfileError(`Nama profil maksimal ${PROFILE_NAME_MAX_LENGTH} karakter.`)
      return
    }

    setProfileError('')
    setProfileSaving(true)
    try {
      await setSetting('profileName', name)
      await setSetting('profilePhoto', profilePhotoInput)
      setProfileNameInput(name)
      toast('Profil berhasil disimpan.')
    } catch (caught) {
      toast(errorMessage(caught), 'error')
    } finally {
      setProfileSaving(false)
    }
  }

  function removeProfilePhoto() {
    setProfilePhotoInput('')
    toast('Foto profil akan dihapus setelah Anda menekan Simpan profil.', 'info')
  }

  async function saveAiSettings() {
    const key = keyInput.trim()
    const model = modelInput.trim() || DEFAULT_GROQ_MODEL
    if (!key) {
      toast('API key Groq belum diisi.', 'error')
      return
    }
    setSavingAi(true)
    try {
      await setSetting('groqKey', key)
      await setSetting('groqModel', model)
      await setSetting('groqVisionModel', visionInput.trim() || DEFAULT_GROQ_VISION_MODEL)
      toast('Pengaturan AI disimpan.')
    } catch (caught) {
      toast(errorMessage(caught), 'error')
    } finally {
      setSavingAi(false)
    }
  }

  async function handleTestAi() {
    const key = keyInput.trim()
    const model = modelInput.trim() || DEFAULT_GROQ_MODEL
    if (!key) {
      setTestError('Isi API key terlebih dahulu.')
      setTestResult('')
      return
    }
    setTesting(true)
    setTestResult('')
    setTestError('')
    try {
      const reply = await testGroq(key, model)
      // Yang lolos tes langsung disimpan, supaya Chat AI memakai model yang sama persis.
      await setSetting('groqKey', key)
      await setSetting('groqModel', model)
      setTestResult(`Berhasil terhubung dan disimpan sebagai model yang dipakai. Jawaban model: "${reply.slice(0, 80)}"`)
    } catch (caught) {
      setTestError(errorMessage(caught))
    } finally {
      setTesting(false)
    }
  }

  async function handleFindModels() {
    const key = keyInput.trim()
    setModelsError('')
    setTestResult('')
    setTestError('')
    if (!key) {
      setModelsError('Isi API key Groq terlebih dahulu untuk mencari model aktif.')
      return
    }
    if (typeof navigator !== 'undefined' && !navigator.onLine) {
      setModelsError('Butuh koneksi internet untuk mencari model Groq yang aktif.')
      return
    }

    setModelsLoading(true)
    try {
      const list = await listGroqChatModels(key)
      setModels(list)
      setModelsFetchedAt(new Date().toISOString())
      setModelFilter('')
      if (list.length === 0) {
        setModelsError('Tidak ada model chat aktif yang ditemukan untuk API key ini.')
      }
    } catch (caught) {
      const message = errorMessage(caught)
      setModels([])
      setModelsFetchedAt('')
      setModelsError(
        message === 'Failed to fetch'
          ? 'Tidak bisa menghubungi Groq. Periksa koneksi internet lalu coba lagi.'
          : message,
      )
    } finally {
      setModelsLoading(false)
    }
  }

  async function removeAiKey() {
    try {
      await setSetting('groqKey', '')
      setKeyInput('')
      setTestResult('')
      setTestError('')
      setConfirmRemoveKey(false)
      toast('API key Groq dihapus dari perangkat.')
    } catch (caught) {
      toast(errorMessage(caught), 'error')
    }
  }

  function openPinModal() {
    setCurrentPin('')
    setNewPin('')
    setConfirmNewPin('')
    setPinError('')
    setPinModalOpen(true)
  }

  async function handleChangePin(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault()
    setPinError('')
    if (!isValidPin(newPin)) {
      setPinError('PIN baru harus 4–6 digit angka.')
      return
    }
    if (newPin !== confirmNewPin) {
      setPinError('Konfirmasi PIN baru belum sama.')
      return
    }
    setPinSaving(true)
    try {
      const success = await changePin(currentPin, newPin)
      if (!success) {
        setPinError('PIN saat ini salah.')
        return
      }
      setPinModalOpen(false)
      toast('PIN berhasil diubah.')
    } catch (caught) {
      setPinError(errorMessage(caught))
    } finally {
      setPinSaving(false)
    }
  }

  async function handleEnableBiometric() {
    setBiometricSaving(true)
    try {
      await setupBiometric()
      toast('Sidik jari / wajah berhasil diaktifkan.')
    } catch (caught) {
      toast(errorMessage(caught), 'error')
    } finally {
      setBiometricSaving(false)
    }
  }

  function handleDisableBiometric() {
    disableBiometric()
    toast('Sidik jari / wajah dinonaktifkan. PIN tetap bisa dipakai.')
  }

  async function handleExportJson() {
    try {
      const backup = await buildBackup()
      downloadJson(backup, `RF-Uangku-backup-${todayISO()}.json`)
      await setSetting('lastBackupAt', new Date().toISOString())
      toast('Backup JSON berhasil diunduh. Simpan file di tempat aman.')
    } catch (caught) {
      toast(errorMessage(caught), 'error')
    }
  }

  async function handleExportEncrypted(password: string) {
    const backup = await buildBackup()
    const encrypted = await encryptBackup(backup, password)
    downloadJson(encrypted, `RF-Uangku-backup-terenkripsi-${todayISO()}.json`)
    await setSetting('lastBackupAt', new Date().toISOString())
    setEncryptDialogOpen(false)
    toast('Backup terenkripsi berhasil diunduh. Simpan password dengan aman.')
  }

  async function handleDecryptBackup(password: string) {
    if (!pendingEncrypted) return
    const decrypted = await decryptBackup(pendingEncrypted, password)
    validateBackup(decrypted)
    setPendingEncrypted(null)
    setPendingRestore(decrypted)
  }

  function handleExportCsv() {
    if (transactions.length === 0) {
      toast('Belum ada transaksi untuk diekspor.', 'info')
      return
    }
    downloadCsv(
      toCsv(transactions, allAccounts, allCategories),
      `RF-Uangku-transaksi-${todayISO()}.csv`,
    )
    toast('CSV transaksi berhasil diunduh.')
  }

  async function handleFileChange(event: React.ChangeEvent<HTMLInputElement>) {
    const file = event.target.files?.[0]
    event.target.value = ''
    if (!file) return
    try {
      const text = await file.text()
      const parsed: unknown = JSON.parse(text)
      if (isEncryptedBackup(parsed)) {
        setPendingEncrypted(parsed)
        return
      }
      validateBackup(parsed)
      setPendingRestore(parsed)
    } catch (caught) {
      toast(errorMessage(caught), 'error')
    }
  }

  async function handleRestore() {
    if (!pendingRestore) return
    setRestoring(true)
    try {
      await restoreBackup(pendingRestore)
      setPendingRestore(null)
      toast('Data berhasil dipulihkan dari backup.')
    } catch (caught) {
      toast(errorMessage(caught), 'error')
    } finally {
      setRestoring(false)
    }
  }

  async function handleClearTransactions() {
    try {
      await db.transaction('rw', db.transactions, db.transfers, db.receipts, db.trash, async () => {
        await db.receipts.clear()
        await db.trash.clear()
        await db.transactions.clear()
        await db.transfers.clear()
      })
      setConfirmClearTx(false)
      toast('Semua transaksi telah dihapus.')
    } catch (caught) {
      toast(errorMessage(caught), 'error')
    }
  }

  async function handleResetMaster() {
    try {
      await resetMasterData()
      setConfirmReset(false)
      toast('Data master dan transaksi telah direset.')
    } catch (caught) {
      toast(errorMessage(caught), 'error')
    }
  }

  async function handleInstall() {
    try {
      const accepted = await promptInstall()
      if (accepted) toast('RF Uangku berhasil dipasang di HP.')
    } catch (caught) {
      toast(errorMessage(caught), 'error')
    }
  }

  const filteredModels = models.filter((model) =>
    model.id.toLowerCase().includes(modelFilter.trim().toLowerCase()),
  )
  const currentModelNotActive =
    models.length > 0 && !models.some((model) => model.id === modelInput.trim())
  const modelsFetchedLabel = modelsFetchedAt ? formatDateTime(new Date(modelsFetchedAt)) : ''

  const secProfil = (
      <Section
        id="profil"
        icon={<UserRound className="h-5 w-5" />}
        title="Profil"
      >
        <div className="flex flex-col gap-4 sm:flex-row sm:items-start">
          <div className="flex flex-col items-center gap-2">
            <div className="flex h-20 w-20 items-center justify-center overflow-hidden rounded-full bg-emerald-600 text-xl font-extrabold text-white shadow-sm ring-4 ring-emerald-50 dark:ring-emerald-950/60">
              {profilePhotoInput ? (
                <img
                  src={profilePhotoInput}
                  alt="Foto profil"
                  className="h-full w-full object-cover"
                />
              ) : (
                <span>{profileInitials(profileNameInput)}</span>
              )}
            </div>
            <div className="flex flex-wrap justify-center gap-1.5">
              <Button
                size="sm"
                variant="outline"
                onClick={() => profilePhotoInputRef.current?.click()}
                loading={photoProcessing}
              >
                <Camera className="h-3.5 w-3.5" />
                {profilePhotoInput ? 'Ganti foto' : 'Pilih foto'}
              </Button>
              {profilePhotoInput && (
                <Button
                  size="sm"
                  variant="ghost"
                  onClick={removeProfilePhoto}
                  disabled={photoProcessing}
                >
                  <Trash2 className="h-3.5 w-3.5" />
                  Hapus
                </Button>
              )}
            </div>
            <input
              ref={profilePhotoInputRef}
              type="file"
              accept="image/*"
              className="hidden"
              onChange={(event) => void handleProfilePhotoChange(event)}
            />
          </div>

          <div className="flex-1 space-y-3">
            <Input
              label="Nama profil"
              value={profileNameInput}
              onChange={(event) => {
                setProfileNameInput(event.target.value)
                if (profileError) setProfileError('')
              }}
              maxLength={PROFILE_NAME_MAX_LENGTH}
              placeholder="Contoh: Rafi"
              leftIcon={<UserRound className="h-4 w-4" />}
              error={profileError}
              hint={`Maks. ${PROFILE_NAME_MAX_LENGTH} karakter.`}
            />
            <div className="flex flex-wrap items-center gap-2">
              <Button
                size="sm"
                onClick={() => void saveProfile()}
                loading={profileSaving}
                disabled={photoProcessing}
              >
                <Save className="h-3.5 w-3.5" />
                Simpan profil
              </Button>
              <span className="text-[11px] text-slate-500 dark:text-slate-400">
                {profilePhotoInput ? 'Foto siap disimpan.' : 'Belum ada foto profil.'}
              </span>
            </div>
          </div>
        </div>
      </Section>
  )

  const secKeamanan = (
      <Section
        id="keamanan"
        icon={<ShieldCheck className="h-5 w-5" />}
        title="Keamanan"
      >
        <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
          <div className="flex items-center gap-3">
            <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-emerald-50 text-emerald-600 dark:bg-emerald-950/60 dark:text-emerald-300">
              <KeyRound className="h-5 w-5" />
            </div>
            <div>
              <p className="text-sm font-bold text-slate-800 dark:text-slate-100">
                {hasPinConfigured ? 'PIN aktif' : 'PIN belum dibuat'}
              </p>
            </div>
          </div>
          <div className="flex flex-wrap gap-2">
            <Button variant="outline" size="sm" onClick={openPinModal}>
              Ubah PIN
            </Button>
            <Button variant="secondary" size="sm" onClick={lock} disabled={!hasPinConfigured}>
              <Lock className="h-3.5 w-3.5" />
              Kunci sekarang
            </Button>
          </div>
        </div>
        <div className="mt-3 flex flex-col gap-3 border-t border-slate-100 pt-3 dark:border-slate-800 sm:flex-row sm:items-center sm:justify-between">
          <div className="flex items-center gap-3">
            <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-sky-50 text-sky-600 dark:bg-sky-950/60 dark:text-sky-300">
              <Fingerprint className="h-5 w-5" />
            </div>
            <div>
              <p className="text-sm font-bold text-slate-800 dark:text-slate-100">
                {biometricEnabled ? 'Sidik jari / wajah aktif' : 'Sidik jari / wajah belum aktif'}
              </p>
              {!biometricSupported && (
                <p className="text-xs text-slate-500 dark:text-slate-400">Tidak didukung di perangkat ini.</p>
              )}
            </div>
          </div>
          <div className="flex flex-wrap gap-2">
            {biometricEnabled ? (
              <>
                <Button
                  variant="outline"
                  size="sm"
                  onClick={() => void handleEnableBiometric()}
                  loading={biometricSaving}
                  disabled={!biometricSupported}
                >
                  <Fingerprint className="h-3.5 w-3.5" />
                  Daftarkan ulang
                </Button>
                <Button
                  variant="ghost"
                  size="sm"
                  onClick={handleDisableBiometric}
                  disabled={biometricSaving}
                >
                  Nonaktifkan
                </Button>
              </>
            ) : (
              <Button
                variant="outline"
                size="sm"
                onClick={() => void handleEnableBiometric()}
                loading={biometricSaving}
                disabled={!biometricSupported}
              >
                <Fingerprint className="h-3.5 w-3.5" />
                Aktifkan
              </Button>
            )}
          </div>
        </div>
        <p className="mt-3 rounded-xl bg-amber-50 px-3 py-2 text-[11px] leading-relaxed text-amber-800 dark:bg-amber-950/40 dark:text-amber-200">
          Lupa PIN? Dari layar kunci, pilih “Lupa PIN?” untuk mereset PIN dan sidik jari / wajah. Data
          transaksi tetap tersimpan. Jangan bagikan perangkat dalam keadaan terbuka.
        </p>
      </Section>
  )

  const secTampilan = (
      <Section
        id="tampilan"
        icon={<Palette className="h-5 w-5" />}
        title="Tampilan"
      >
        <div className="grid grid-cols-3 gap-2">
          <ThemeButton
            label="Terang"
            icon={<Sun className="h-4 w-4" />}
            active={theme === 'light'}
            onClick={() => setTheme('light' as ThemeMode)}
          />
          <ThemeButton
            label="Gelap"
            icon={<Moon className="h-4 w-4" />}
            active={theme === 'dark'}
            onClick={() => setTheme('dark' as ThemeMode)}
          />
          <ThemeButton
            label="Sistem"
            icon={<Monitor className="h-4 w-4" />}
            active={theme === 'system'}
            onClick={() => setTheme('system' as ThemeMode)}
          />
        </div>
      </Section>
  )

  const secSinkron = (
      <Section
        id="sinkronisasi"
        icon={<Cloud className="h-5 w-5" />}
        title="Sinkronisasi cloud"
      >
        <SyncSection />
      </Section>
  )

  const secNotif = (
      <Section
        id="notifikasi"
        icon={<BellRing className="h-5 w-5" />}
        title="Notifikasi"
      >
        <BudgetAlertSettings />
      </Section>
  )

  const secWidget = (
      <Section
        id="widget"
        icon={<Palette className="h-5 w-5" />}
        title="Widget layar utama"
      >
        <WidgetSettings />
      </Section>
  )

  const secBankNotif = (
      <Section
        id="notifikasi-bank"
        icon={<BellRing className="h-5 w-5" />}
        title="Baca notifikasi bank & e-wallet"
      >
        <BankNotifSettings />
      </Section>
  )

  const secAi = (
      <Section
        id="ai"
        icon={<MessageSquare className="h-5 w-5" />}
        title="AI Groq"
      >
        <div className="space-y-3">
          <div className="flex gap-2">
            <div className="flex-1">
              <Input
                label="API Key Groq"
                type={showKey ? 'text' : 'password'}
                value={keyInput}
                onChange={(event) => setKeyInput(event.target.value)}
                placeholder="gsk_..."
                leftIcon={<KeyRound className="h-4 w-4" />}
                autoComplete="off"
                spellCheck={false}
              />
            </div>
            <button
              type="button"
              onClick={() => setShowKey((value) => !value)}
              className="mt-6 flex h-11 w-11 shrink-0 items-center justify-center rounded-xl border border-slate-200 text-slate-500 transition hover:bg-slate-50 dark:border-slate-700 dark:text-slate-400 dark:hover:bg-slate-800"
              aria-label={showKey ? 'Sembunyikan API key' : 'Tampilkan API key'}
            >
              {showKey ? <EyeOff className="h-4 w-4" /> : <Eye className="h-4 w-4" />}
            </button>
          </div>

          <div className="flex flex-wrap gap-2">
            <Button size="sm" onClick={() => void saveAiSettings()} loading={savingAi}>
              <Save className="h-3.5 w-3.5" />
              Simpan pengaturan AI
            </Button>
            <Button
              size="sm"
              variant="outline"
              onClick={() => void handleTestAi()}
              loading={testing}
            >
              <TestTube2 className="h-3.5 w-3.5" />
              Tes koneksi
            </Button>
            {groqKey && (
              <Button size="sm" variant="ghost" onClick={() => setConfirmRemoveKey(true)}>
                <Trash2 className="h-3.5 w-3.5" />
                Hapus key
              </Button>
            )}
          </div>

          <Collapsible
            title="Lanjutan"
            description="Pilih model, baca struk, dan cari model aktif"
          >
          <Input
            label="Model Groq"
            value={modelInput}
            onChange={(event) => setModelInput(event.target.value)}
            list="groq-models"
            hint={
              (modelInput.trim() || DEFAULT_GROQ_MODEL) !== groqModel
                ? `Belum dipakai Chat AI (yang aktif: ${groqModel}). Tekan Tes atau Simpan.`
                : undefined
            }
            spellCheck={false}
          />
          <datalist id="groq-models">
            {GROQ_MODELS.map((model) => (
              <option key={model} value={model} />
            ))}
          </datalist>

          <Input
            label="Model untuk baca struk (gambar)"
            value={visionInput}
            onChange={(event) => setVisionInput(event.target.value)}
            hint={`Model yang bisa membaca gambar. Default: ${DEFAULT_GROQ_VISION_MODEL}.`}
            spellCheck={false}
          />

            <div className="flex flex-wrap gap-2">
            <Button
              size="sm"
              variant="outline"
              onClick={() => void handleFindModels()}
              loading={modelsLoading}
            >
              <Search className="h-3.5 w-3.5" />
              Cari model aktif
            </Button>
            </div>

          <p className="flex items-center gap-1.5 text-[11px] text-slate-500 dark:text-slate-400">
            <WifiOff className="h-3.5 w-3.5" />
            Pencarian model membutuhkan koneksi internet. Daftar diambil langsung dari Groq.
          </p>

          {modelsError && (
            <div className="flex items-start gap-2 rounded-xl bg-amber-50 px-3 py-2.5 text-xs text-amber-800 dark:bg-amber-950/40 dark:text-amber-200">
              <AlertTriangle className="mt-0.5 h-4 w-4 shrink-0" />
              <p>{modelsError}</p>
            </div>
          )}

          {models.length > 0 && (
            <div className="rounded-xl border border-emerald-200 bg-emerald-50/40 p-3 dark:border-emerald-900 dark:bg-emerald-950/20">
              <div className="flex flex-wrap items-start justify-between gap-2">
                <div>
                  <p className="text-xs font-bold text-emerald-900 dark:text-emerald-200">
                    Model chat aktif
                  </p>
                  <p className="text-[11px] text-emerald-800/70 dark:text-emerald-300/70">
                    {models.length} model ditemukan
                    {modelsFetchedLabel ? ` · ${modelsFetchedLabel}` : ''}
                  </p>
                </div>
                <button
                  type="button"
                  onClick={() => {
                    setModels([])
                    setModelsFetchedAt('')
                    setModelFilter('')
                    setModelsError('')
                  }}
                  className="text-[11px] font-semibold text-slate-500 transition hover:text-slate-800 dark:text-slate-400 dark:hover:text-slate-200"
                >
                  Tutup
                </button>
              </div>

              <div className="mt-2">
                <Input
                  value={modelFilter}
                  onChange={(event) => setModelFilter(event.target.value)}
                  placeholder="Cari nama model..."
                  leftIcon={<Search className="h-4 w-4" />}
                  spellCheck={false}
                />
              </div>

              <div className="mt-2 max-h-56 space-y-1 overflow-y-auto pr-1">
                {filteredModels.length === 0 ? (
                  <p className="px-1 py-2 text-xs text-slate-500 dark:text-slate-400">
                    Tidak ada model yang cocok dengan pencarian.
                  </p>
                ) : (
                  filteredModels.map((model) => {
                    const selected = model.id === modelInput.trim()
                    return (
                      <button
                        key={model.id}
                        type="button"
                        onClick={() => {
                          setModelInput(model.id)
                          setModelsError('')
                          setTestResult('')
                          setTestError('')
                          void setSetting('groqModel', model.id)
                            .then(() => toast(`Model dipakai: ${model.id}`))
                            .catch((caught) => toast(errorMessage(caught), 'error'))
                        }}
                        aria-pressed={selected}
                        className={cn(
                          'flex w-full items-center gap-2 rounded-xl border px-2.5 py-2 text-left transition',
                          selected
                            ? 'border-emerald-300 bg-white dark:border-emerald-800 dark:bg-slate-900'
                            : 'border-transparent bg-white/70 hover:border-emerald-200 hover:bg-white dark:bg-slate-900/60 dark:hover:border-emerald-900 dark:hover:bg-slate-900',
                        )}
                      >
                        <div className="min-w-0 flex-1">
                          <p className="truncate text-xs font-semibold text-slate-800 dark:text-slate-100">
                            {model.id}
                          </p>
                          <p className="mt-0.5 text-[11px] text-slate-500 dark:text-slate-400">
                            {model.ownedBy ? `${model.ownedBy} · ` : ''}
                            {model.contextWindow
                              ? `${Math.round(model.contextWindow / 1000)}k context`
                              : 'Model chat'}
                          </p>
                        </div>
                        {selected ? (
                          <CheckCircle2 className="h-4 w-4 shrink-0 text-emerald-600 dark:text-emerald-400" />
                        ) : (
                          <span className="shrink-0 text-[11px] font-bold text-emerald-600 dark:text-emerald-400">
                            Pakai
                          </span>
                        )}
                      </button>
                    )
                  })
                )}
              </div>

              {currentModelNotActive && (
                <p className="mt-2 text-[11px] leading-relaxed text-amber-700 dark:text-amber-300">
                  Model yang sedang dipakai tidak ada di daftar aktif. Pilih model lain, atau tetap
                  pakai jika Anda yakin model tersebut masih tersedia.
                </p>
              )}
            </div>
          )}

          </Collapsible>

          {testResult && (
            <div className="flex items-start gap-2 rounded-xl bg-emerald-50 px-3 py-2.5 text-xs text-emerald-800 dark:bg-emerald-950/50 dark:text-emerald-200">
              <CheckCircle2 className="mt-0.5 h-4 w-4 shrink-0" />
              <p>{testResult}</p>
            </div>
          )}
          {testError && (
            <div className="flex items-start gap-2 rounded-xl bg-rose-50 px-3 py-2.5 text-xs text-rose-800 dark:bg-rose-950/50 dark:text-rose-200">
              <AlertTriangle className="mt-0.5 h-4 w-4 shrink-0" />
              <p>{testError}</p>
            </div>
          )}

          <div className="rounded-xl bg-slate-50 px-3 py-2.5 text-[11px] leading-relaxed text-slate-500 dark:bg-slate-800/60 dark:text-slate-400">
            <p>
              Buat API key gratis di{' '}
              <a
                href="https://console.groq.com/keys"
                target="_blank"
                rel="noreferrer"
                className="inline-flex items-center gap-1 font-semibold text-emerald-600 underline underline-offset-2 dark:text-emerald-400"
              >
                console.groq.com/keys
                <ExternalLink className="h-3 w-3" />
              </a>
              . Key hanya dikirim langsung dari browser ke Groq saat Anda memakai isi cepat atau
              chat AI, termasuk saat mencari daftar model aktif. Jangan pakai aplikasi ini di
              perangkat bersama.
            </p>
          </div>
        </div>
      </Section>
  )

  const secBackup = (
      <Section
        id="backup"
        icon={<DatabaseBackup className="h-5 w-5" />}
        title="Backup & Data"
        description="Data lokal bisa hilang jika penyimpanan browser dibersihkan. Backup rutin sangat disarankan."
      >
        <div className="mb-4 flex flex-col gap-2 rounded-xl bg-slate-50 px-3 py-2.5 text-xs text-slate-600 dark:bg-slate-800/60 dark:text-slate-300 sm:flex-row sm:items-center sm:justify-between">
          <span>
            Backup terakhir:{' '}
            <span className="font-semibold text-slate-800 dark:text-slate-100">
              {lastBackupLabel}
            </span>
          </span>
          <span className="text-[11px] text-slate-500 dark:text-slate-400">
            {transactions.length} transaksi · {allAccounts.length} rekening · {allCategories.length} kategori
          </span>
        </div>

        <div className="grid gap-2 sm:grid-cols-2">
          <Button onClick={() => void handleExportJson()}>
            <Download className="h-4 w-4" />
            Unduh Backup JSON
          </Button>
          <Button variant="outline" onClick={() => setEncryptDialogOpen(true)}>
            <Lock className="h-4 w-4" />
            Backup Terenkripsi
          </Button>
          <Button variant="outline" onClick={handleExportCsv}>
            <FileSpreadsheet className="h-4 w-4" />
            Ekspor Transaksi CSV
          </Button>
          <Button variant="outline" onClick={() => fileInputRef.current?.click()}>
            <Upload className="h-4 w-4" />
            Pulihkan dari Backup
          </Button>
        </div>

        <input
          ref={fileInputRef}
          type="file"
          accept="application/json,.json"
          className="hidden"
          onChange={(event) => void handleFileChange(event)}
        />

        <div className="mt-4 flex items-start gap-2 rounded-xl bg-amber-50 px-3 py-2.5 text-[11px] leading-relaxed text-amber-800 dark:bg-amber-950/40 dark:text-amber-200">
          <AlertTriangle className="mt-0.5 h-4 w-4 shrink-0" />
          <p>
            Memulihkan backup akan <span className="font-bold">mengganti seluruh data lokal</span>{' '}
            dengan isi file. Unduh backup terbaru dulu jika ragu. File backup JSON berisi seluruh
            transaksi, transfer, rekening, kategori, budget, dan profil. Backup JSON biasa tidak
            dikunci, jadi pakai <span className="font-bold">Backup Terenkripsi</span> jika file akan
            disimpan di cloud atau dikirim lewat chat. Pemulihan mengenali file terenkripsi otomatis.
          </p>
        </div>

        <div className="mt-4">
          <Collapsible
            title="Lanjutan"
            description="Hapus transaksi dan reset data"
            danger
          >
            <div>
              <p className="text-xs font-bold text-slate-700 dark:text-slate-200">Hapus transaksi</p>
              <p className="mt-0.5 text-[11px] text-slate-500 dark:text-slate-400">
                Menghapus seluruh transaksi. Rekening dan kategori tetap ada.
              </p>
              <div className="mt-2">
          <Button variant="danger" size="sm" onClick={() => setConfirmClearTx(true)} disabled={transactions.length === 0}>
            <Trash2 className="h-4 w-4" />
            Hapus Semua Transaksi
          </Button>
              </div>
            </div>
            <div className="border-t border-slate-100 pt-3 dark:border-slate-800">
              <p className="text-xs font-bold text-slate-700 dark:text-slate-200">Zona berbahaya</p>
              <p className="mt-0.5 text-[11px] text-slate-500 dark:text-slate-400">
                Reset ke data awal akan menghapus semua transaksi dan mengembalikan rekening/kategori
                bawaan.
              </p>
              <Button
                variant="danger"
                size="sm"
                className="mt-2"
                onClick={() => setConfirmReset(true)}
              >
                <RefreshCw className="h-3.5 w-3.5" />
                Reset ke data awal
              </Button>
            </div>
          </Collapsible>
        </div>
      </Section>
  )

  const secMaster = (<div id="master"><MasterDataSection /></div>)

  const secAplikasi = (
      <Section
        id="aplikasi"
        icon={<Smartphone className="h-5 w-5" />}
        title="Aplikasi"
      >
        <div className="space-y-3">
          <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
            <div>
              <p className="text-sm font-bold text-slate-800 dark:text-slate-100">
                {isNativeApp() ? 'Aplikasi Android' : installed ? 'Sudah terpasang' : canInstall ? 'Siap dipasang' : 'Pasang manual'}
              </p>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                Versi {APP_VERSION}
              </p>
            </div>
            {isNativeApp() ? null : installed ? (
              <span className="inline-flex items-center gap-1.5 rounded-full bg-emerald-50 px-3 py-1.5 text-xs font-semibold text-emerald-700 dark:bg-emerald-950/60 dark:text-emerald-300">
                <CheckCircle2 className="h-3.5 w-3.5" />
                Terpasang
              </span>
            ) : canInstall ? (
              <Button size="sm" onClick={() => void handleInstall()}>
                <Download className="h-3.5 w-3.5" />
                Pasang aplikasi
              </Button>
            ) : (
              <span className="text-[11px] text-slate-500 dark:text-slate-400">
                Gunakan menu browser
              </span>
            )}
          </div>
          {isNativeApp() && <NativeUpdateRow />}

          {!isNativeApp() && (
          <div className="rounded-xl bg-slate-50 px-3 py-2.5 text-[11px] leading-relaxed text-slate-500 dark:bg-slate-800/60 dark:text-slate-400">
            <p className="font-semibold text-slate-700 dark:text-slate-200">Android / Chrome:</p>
            <p>Menu ⋮ → “Tambahkan ke layar utama” / “Install app”.</p>
            <p className="mt-1.5 font-semibold text-slate-700 dark:text-slate-200">iPhone / Safari:</p>
            <p>Tombol Bagikan → “Tambahkan ke Layar Utama”.</p>
          </div>
          )}
        </div>
      </Section>
  )

  const secTentang = (
      <Section
        id="tentang"
        icon={<Info className="h-5 w-5" />}
        title="Tentang RF Uangku"
      >
        <div className="space-y-4">
          <p className="text-sm leading-relaxed text-slate-600 dark:text-slate-300">
            <span className="font-bold text-slate-900 dark:text-slate-100">RF Uangku</span> membantu
            keluarga mencatat uang masuk dan keluar dengan cepat, lalu melihat ke mana uangnya pergi
            tanpa ribet.
          </p>

          <div className="flex flex-wrap gap-1.5">
            {[
              'Catat cepat dengan AI',
              'Transfer & biaya admin',
              'Budget & peringatan',
              'Transaksi & tagihan berulang',
              'Target tabungan',
              'Hutang & piutang',
              'Laporan PDF/CSV',
              'Kekayaan bersih',
            ].map((feature) => (
              <span
                key={feature}
                className="rounded-full bg-emerald-50 px-2.5 py-1 text-[11px] font-semibold text-emerald-700 dark:bg-emerald-950/50 dark:text-emerald-300"
              >
                {feature}
              </span>
            ))}
          </div>

          <div className="border-t border-slate-100 pt-3 text-center text-[11px] text-slate-500 dark:border-slate-800 dark:text-slate-400">
            <p className="font-semibold text-slate-600 dark:text-slate-300">
              Copyright © rf_family
            </p>
            <p className="mt-0.5">Versi {APP_VERSION} · Semua hak dilindungi.</p>
          </div>
        </div>
      </Section>
  )

  const themeLabel = theme === 'dark' ? 'Gelap' : theme === 'light' ? 'Terang' : 'Ikuti sistem'
  const settingsGroups: SettingsGroup[] = [
    {
      id: 'akun',
      title: 'Akun & Keamanan',
      icon: <UserRound className="h-5 w-5" />,
      summary: `${profileName} · PIN ${hasPinConfigured ? 'aktif' : 'belum diatur'}`,
      sections: [
        { id: 'profil', title: 'Profil', description: 'Nama dan foto profil', keywords: 'nama foto avatar' },
        { id: 'keamanan', title: 'Keamanan', description: 'PIN, kunci aplikasi, sidik jari', keywords: 'pin kunci biometrik fingerprint lock password' },
      ],
      content: (
        <>
          {secProfil}
          {secKeamanan}
        </>
      ),
    },
    {
      id: 'tampilan-notifikasi',
      title: 'Tampilan & Notifikasi',
      icon: <Palette className="h-5 w-5" />,
      summary: `Tema ${themeLabel}`,
      sections: [
        { id: 'tampilan', title: 'Tampilan', description: 'Tema terang, gelap, atau ikuti sistem', keywords: 'tema gelap terang dark light mode' },
        { id: 'notifikasi', title: 'Notifikasi', description: 'Peringatan budget dan pengingat tagihan', keywords: 'budget tagihan pengingat peringatan alert' },
        ...(isNativeApp()
          ? [{ id: 'notifikasi-bank', title: 'Baca notifikasi bank & e-wallet', description: 'Transaksi otomatis dari notifikasi', keywords: 'notifikasi bank ewallet dana ovo gopay bca bri otomatis baca deteksi' }, { id: 'widget', title: 'Widget layar utama', description: 'Saldo dan tren di layar utama HP', keywords: 'widget saldo sembunyikan tren rekening layar utama' }]
          : []),
      ],
      content: (
        <>
          {secTampilan}
          {secNotif}
          {isNativeApp() && secBankNotif}
          {isNativeApp() && secWidget}
        </>
      ),
    },
    {
      id: 'data',
      title: 'Data & Sinkronisasi',
      icon: <DatabaseBackup className="h-5 w-5" />,
      summary: `Backup: ${lastBackupLabel}`,
      sections: [
        { id: 'sinkronisasi', title: 'Sinkronisasi cloud', description: 'Samakan data antar perangkat lewat Supabase', keywords: 'supabase google login sync cloud' },
        { id: 'backup', title: 'Backup & Data', description: 'Unduh, pulihkan, ekspor CSV, dan reset data', keywords: 'backup restore pulihkan ekspor csv json reset hapus impor' },
        { id: 'master', title: 'Rekening & Kategori', description: 'Kelola rekening dan kategori', keywords: 'rekening kategori akun master ikon warna' },
      ],
      content: (
        <>
          {secSinkron}
          {secBackup}
          {secMaster}
        </>
      ),
    },
    {
      id: 'ai-group',
      title: 'AI Groq',
      icon: <MessageSquare className="h-5 w-5" />,
      summary: groqKey ? 'API key tersimpan' : 'Belum diatur',
      sections: [
        { id: 'ai', title: 'AI Groq', description: 'API key dan model untuk isi cepat dan chat', keywords: 'groq api key model chat ai kecerdasan' },
      ],
      content: <>{secAi}</>,
    },
    {
      id: 'aplikasi-group',
      title: 'Aplikasi',
      icon: <Smartphone className="h-5 w-5" />,
      summary: installed ? 'Sudah terpasang' : `Versi ${APP_VERSION}`,
      sections: [
        { id: 'aplikasi', title: 'Pasang aplikasi', description: 'Pasang di layar utama HP', keywords: 'install pwa pasang layar utama' },
        { id: 'tentang', title: 'Tentang RF Uangku', description: 'Versi dan informasi aplikasi', keywords: 'versi tentang info' },
      ],
      content: (
        <>
          {secAplikasi}
          {secTentang}
        </>
      ),
    },
  ]

  return (
    <div className="space-y-4">
      <SettingsShell
        groups={settingsGroups}
        targetId={location.hash.slice(1)}
        top={
          <div className="space-y-4">
            <div>
              <p className="text-xs font-semibold uppercase tracking-wide text-accent">
                Preferensi & Data
              </p>
              <h2 className="mt-1 text-xl font-extrabold tracking-tight text-slate-900 dark:text-slate-100 sm:text-2xl">
                Pengaturan
              </h2>
              <p className="mt-0.5 text-sm text-slate-500 dark:text-slate-400">
                Semua pengaturan dan data disimpan di perangkat ini.
              </p>
            </div>

            <div className="grid gap-3 sm:grid-cols-3">
              <MiniStat tone="bg-sky-100 text-sky-700 dark:bg-sky-950/60 dark:text-sky-300" label="Transaksi" value={String(transactions.length)} icon={<HardDrive className="h-4 w-4" />} />
              <MiniStat tone="bg-emerald-100 text-emerald-700 dark:bg-emerald-950/60 dark:text-emerald-300" label="Rekening aktif" value={String(accounts.length)} icon={<DatabaseBackup className="h-4 w-4" />} />
              <MiniStat tone="bg-violet-100 text-violet-700 dark:bg-violet-950/60 dark:text-violet-300" label="Kategori aktif" value={String(categories.length)} icon={<Tag className="h-4 w-4" />} />
            </div>

          </div>
        }
      />

      <Modal
        open={pinModalOpen}
        onClose={() => setPinModalOpen(false)}
        title="Ubah PIN"
        description="Masukkan PIN saat ini, lalu buat PIN baru 4–6 digit."
        size="sm"
      >
        <form onSubmit={handleChangePin} className="space-y-3">
          <Input
            label="PIN saat ini"
            type="password"
            inputMode="numeric"
            maxLength={6}
            autoFocus
            value={currentPin}
            onChange={(event) => setCurrentPin(event.target.value.replace(/\D/g, ''))}
            placeholder="PIN lama"
            leftIcon={<KeyRound className="h-4 w-4" />}
          />
          <Input
            label="PIN baru"
            type="password"
            inputMode="numeric"
            maxLength={6}
            value={newPin}
            onChange={(event) => setNewPin(event.target.value.replace(/\D/g, ''))}
            placeholder="4–6 digit"
          />
          <Input
            label="Ulangi PIN baru"
            type="password"
            inputMode="numeric"
            maxLength={6}
            value={confirmNewPin}
            onChange={(event) => setConfirmNewPin(event.target.value.replace(/\D/g, ''))}
            placeholder="Ulangi PIN baru"
            error={pinError}
          />
          <div className="flex justify-end gap-2 pt-1">
            <Button type="button" variant="outline" onClick={() => setPinModalOpen(false)} disabled={pinSaving}>
              Batal
            </Button>
            <Button type="submit" loading={pinSaving}>
              Simpan PIN
            </Button>
          </div>
        </form>
      </Modal>

      <ConfirmDialog
        open={confirmRemoveKey}
        title="Hapus API key Groq?"
        message="Fitur isi cepat dan chat AI tidak akan bisa dipakai sampai Anda memasukkan key baru. Transaksi yang sudah ada tidak terpengaruh."
        confirmLabel="Hapus key"
        danger
        onCancel={() => setConfirmRemoveKey(false)}
        onConfirm={() => void removeAiKey()}
      />

      <BackupPasswordDialog
        open={encryptDialogOpen}
        mode="encrypt"
        onSubmit={handleExportEncrypted}
        onCancel={() => setEncryptDialogOpen(false)}
      />

      <BackupPasswordDialog
        open={Boolean(pendingEncrypted)}
        mode="decrypt"
        onSubmit={handleDecryptBackup}
        onCancel={() => setPendingEncrypted(null)}
      />

      <ConfirmDialog
        open={Boolean(pendingRestore)}
        title="Pulihkan data dari backup?"
        message="Seluruh transaksi, rekening, dan kategori saat ini akan diganti dengan isi file backup. Profil juga ikut dipulihkan jika tersedia di file. Tindakan ini tidak bisa dibatalkan."
        confirmLabel="Pulihkan data"
        danger
        loading={restoring}
        onCancel={() => setPendingRestore(null)}
        onConfirm={() => void handleRestore()}
      />

      <ConfirmDialog
        open={confirmClearTx}
        title="Hapus semua transaksi?"
        message="Semua transaksi dan transfer antar rekening akan dihapus permanen. Rekening dan kategori tetap ada. Sebaiknya unduh backup JSON terlebih dahulu."
        confirmLabel="Hapus semua"
        danger
        onCancel={() => setConfirmClearTx(false)}
        onConfirm={() => void handleClearTransactions()}
      />

      <ConfirmDialog
        open={confirmReset}
        title="Reset ke data awal?"
        message="Semua transaksi, target tabungan, dan hutang/piutang akan dihapus, lalu rekening dan kategori dikembalikan ke daftar bawaan. Tindakan ini tidak bisa dibatalkan."
        confirmLabel="Reset data"
        danger
        onCancel={() => setConfirmReset(false)}
        onConfirm={() => void handleResetMaster()}
      />
    </div>
  )
}

interface SectionProps {
  id?: string
  icon: ReactNode
  title: string
  description?: string
  children: ReactNode
}

function Section({ id, icon, title, description, children }: SectionProps) {
  return (
    <section
      id={id}
      className="rounded-2xl glass"
    >
      <div className="flex items-start gap-3 border-b border-slate-100 px-4 py-4 dark:border-slate-800 sm:px-5">
        <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-emerald-50 text-emerald-600 dark:bg-emerald-950/60 dark:text-emerald-300">
          {icon}
        </div>
        <div>
          <h3 className="text-base font-bold text-slate-900 dark:text-slate-100">{title}</h3>
          {description && (
            <p className="mt-0.5 text-xs leading-relaxed text-slate-500 dark:text-slate-400">
              {description}
            </p>
          )}
        </div>
      </div>
      <div className="p-4 sm:p-5">{children}</div>
    </section>
  )
}

interface ThemeButtonProps {
  label: string
  icon: ReactNode
  active: boolean
  onClick: () => void
}

function ThemeButton({ label, icon, active, onClick }: ThemeButtonProps) {
  return (
    <button
      type="button"
      onClick={onClick}
      className={`flex flex-col items-center gap-1.5 rounded-xl border px-2 py-3 text-xs font-semibold transition ${
        active
          ? 'border-emerald-500 bg-emerald-50 text-emerald-700 ring-2 ring-emerald-500/20 dark:border-emerald-500 dark:bg-emerald-950/50 dark:text-emerald-300'
          : 'border-slate-200 bg-white text-slate-500 hover:bg-slate-50 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-400 dark:hover:bg-slate-800'
      }`}
    >
      {icon}
      {label}
    </button>
  )
}

interface MiniStatProps {
  label: string
  value: string
  icon: ReactNode
  /** Kelas warna kotak ikon. */
  tone: string
}

function MiniStat({ label, value, icon, tone }: MiniStatProps) {
  return (
    <div className="flex items-center gap-3 rounded-2xl glass p-3.5">
      <span className={`flex h-9 w-9 items-center justify-center rounded-xl ${tone}`}>
        {icon}
      </span>
      <div>
        <p className="text-[11px] font-semibold uppercase tracking-wide text-slate-500 dark:text-slate-400">
          {label}
        </p>
        <p className="text-lg font-extrabold text-slate-800 dark:text-slate-100">{value}</p>
      </div>
    </div>
  )
}

import { useState } from 'react'
import { Search, SlidersHorizontal, X } from 'lucide-react'
import type { Account, Category, ReportType } from '../../types'
import type { TagCount } from '../../lib/tags'
import { Input } from '../ui/Input'
import { Select } from '../ui/Select'
import { Button } from '../ui/Button'
import { categoryLabel, groupIdSet } from '../../lib/categoryTree'
import { cn } from '../../lib/utils'

export interface TransactionFilterState {
  search: string
  type: ReportType
  accountId: string
  categoryId: string
  dateFrom: string
  dateTo: string
  tag: string
}

interface TransactionFiltersProps {
  filters: TransactionFilterState
  onChange: (filters: TransactionFilterState) => void
  accounts: Account[]
  categories: Category[]
  tags?: TagCount[]
}

export function TransactionFilters({
  filters,
  onChange,
  accounts,
  categories,
  tags = [],
}: TransactionFiltersProps) {
  const visibleCategories =
    filters.type === 'all'
      ? categories
      : categories.filter((category) => category.type === filters.type)

  const groups = groupIdSet(categories)
  // Di HP hanya kolom cari yang selalu tampil; sisanya dilipat agar daftar transaksi tidak terdorong ke bawah.
  const [open, setOpen] = useState(false)
  const activeCount = [
    filters.type !== 'all',
    filters.accountId !== 'all',
    filters.categoryId !== 'all',
    filters.dateFrom !== '',
    filters.dateTo !== '',
    filters.tag !== 'all',
  ].filter(Boolean).length
  const showFooter = open || activeCount > 0 || filters.search !== ''

  function update(patch: Partial<TransactionFilterState>) {
    onChange({ ...filters, ...patch })
  }

  function reset() {
    onChange({
      search: '',
      type: 'all',
      accountId: 'all',
      categoryId: 'all',
      dateFrom: '',
      dateTo: '',
      tag: 'all',
    })
  }

  return (
    <div className="rounded-2xl glass p-3.5 sm:p-4">
      <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-6">
        <div className="lg:col-span-2">
          <Input
            label="Cari"
            value={filters.search}
            onChange={(event) => update({ search: event.target.value })}
            placeholder="Catatan, kategori, rekening..."
            leftIcon={<Search className="h-4 w-4" />}
          />
        </div>
        <div className="sm:hidden">
          <Button
            type="button"
            variant="outline"
            className="w-full"
            aria-expanded={open}
            aria-controls="filter-lanjutan"
            onClick={() => setOpen((value) => !value)}
          >
            <SlidersHorizontal className="h-4 w-4" aria-hidden="true" />
            {open ? 'Sembunyikan filter' : 'Filter lainnya'}
            {activeCount > 0 ? ` (${activeCount} aktif)` : ''}
          </Button>
        </div>
        <div id="filter-lanjutan" className={cn('sm:contents', open ? 'contents' : 'hidden')}>
        <Select
          label="Jenis"
          value={filters.type}
          onChange={(event) =>
            update({
              type: event.target.value as ReportType,
              categoryId: 'all',
            })
          }
        >
          <option value="all">Semua</option>
          <option value="income">Pemasukan</option>
          <option value="expense">Pengeluaran</option>
        </Select>
        <Select
          label="Rekening"
          value={filters.accountId}
          onChange={(event) => update({ accountId: event.target.value })}
        >
          <option value="all">Semua rekening</option>
          {accounts.map((account) => (
            <option key={account.id} value={account.id}>
              {account.name}
              {account.archived ? ' (arsip)' : ''}
            </option>
          ))}
        </Select>
        <Select
          label="Kategori"
          value={filters.categoryId}
          onChange={(event) => update({ categoryId: event.target.value })}
        >
          <option value="all">Semua kategori</option>
          {visibleCategories.map((category) => (
            <option key={category.id} value={category.id}>
              {categoryLabel(category, categories)}
              {groups.has(category.id) ? ' (semua)' : ''}
              {category.archived ? ' (arsip)' : ''}
            </option>
          ))}
        </Select>
        {tags.length > 0 && (
          <Select
            label="Tag"
            value={filters.tag}
            onChange={(event) => update({ tag: event.target.value })}
          >
            <option value="all">Semua tag</option>
            {tags.map((item) => (
              <option key={item.tag} value={item.tag}>
                #{item.tag} ({item.count})
              </option>
            ))}
          </Select>
        )}
        <div className="grid grid-cols-2 gap-2">
          <Input
            label="Dari"
            type="date"
            value={filters.dateFrom}
            onChange={(event) => update({ dateFrom: event.target.value })}
          />
          <Input
            label="Sampai"
            type="date"
            value={filters.dateTo}
            onChange={(event) => update({ dateTo: event.target.value })}
          />
        </div>
        </div>
      </div>
      <div className={cn('mt-3 items-center justify-between', showFooter ? 'flex' : 'hidden sm:flex')}>
        <p className="text-[11px] text-slate-500 dark:text-slate-400">
          Filter tanggal memakai format tanggal transaksi.
        </p>
        <Button type="button" variant="ghost" size="sm" onClick={reset}>
          <X className="h-3.5 w-3.5" />
          Reset filter
        </Button>
      </div>
    </div>
  )
}

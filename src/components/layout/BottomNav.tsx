import { NavLink } from 'react-router-dom'
import { NAV_ITEMS } from './nav'
import { cn } from '../../lib/utils'
import { SECTION_ACTIVE, SECTION_ICON } from './navTone'

/** Bilah navigasi mengambang berbentuk kapsul dengan efek kaca. */
export function BottomNav() {
  return (
    <nav className="pointer-events-none fixed inset-x-0 bottom-0 z-40 px-3 pb-[calc(0.75rem+max(env(safe-area-inset-bottom),var(--inset-bottom)))] lg:hidden">
      <div className="glass-strong pointer-events-auto mx-auto grid max-w-lg grid-cols-5 gap-1 rounded-full p-1.5">
        {NAV_ITEMS.map((item) => {
          const Icon = item.icon
          return (
            <NavLink
              key={item.to}
              to={item.to}
              className={({ isActive }) =>
                cn(
                  'flex flex-col items-center gap-0.5 rounded-full px-1 py-2 text-[10px] font-semibold transition',
                  isActive
                    ? SECTION_ACTIVE[item.tone]
                    : 'text-slate-600 hover:text-slate-900 dark:text-slate-400 dark:hover:text-slate-200',
                )
              }
            >
              {({ isActive }: { isActive: boolean }) => (
                <>
                  <Icon className={cn('h-5 w-5', !isActive && SECTION_ICON[item.tone])} aria-hidden="true" />
                  {item.shortLabel}
                </>
              )}
            </NavLink>
          )
        })}
      </div>
    </nav>
  )
}

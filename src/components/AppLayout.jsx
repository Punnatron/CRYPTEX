import { Outlet, useLocation } from 'react-router-dom'
import { useEffect, useState } from 'react'
import { useAuth } from '../context/AuthContext'
import Sidebar from './Sidebar'
import { Blocks, Moon, Sun } from 'lucide-react'

const PAGE_TITLES = {
  '/customer-management': 'Customer Management',
  '/customer-kyc': 'Customer KYC',
  '/accounts-assets': 'Accounts & Assets',
  '/transactions': 'Transactions',
  '/aml-monitoring': 'AML Monitoring',
  '/travel-rule': 'Travel Rule Review',
  '/blockchain-risk': 'Blockchain Risk'
}

export default function AppLayout() {
  const { profile, role, user } = useAuth()
  const location = useLocation()
  const [theme, setTheme] = useState(() => {
    try { return localStorage.getItem('cryptex-theme') || 'light' } catch { return 'light' }
  })

  useEffect(() => {
    document.documentElement.setAttribute('data-theme', theme)
    try { localStorage.setItem('cryptex-theme', theme) } catch { /* Theme still applies for this session. */ }
  }, [theme])

  const pageTitle =
    PAGE_TITLES[location.pathname] || 'CRYPTEX'

  const displayName =
    profile?.full_name ||
    user?.user_metadata?.full_name ||
    user?.email?.split('@')[0] ||
    'User'

  return (
    <div className="dashboard-layout">
      <Sidebar />

      <main className="dashboard-main">
        <header className="topbar">
          <div className="topbar-title">
            <span className="breadcrumb">
              CRYPTEX / MANAGEMENT
            </span>
            <h1>{pageTitle}</h1>
          </div>

          <div className="topbar-actions">
            <button
              type="button"
              className="theme-toggle"
              onClick={() => setTheme(current => current === 'light' ? 'dark' : 'light')}
              aria-label={theme === 'light' ? 'Switch to dark mode' : 'Switch to light mode'}
              title={theme === 'light' ? 'Switch to dark mode' : 'Switch to light mode'}
            >
              {theme === 'light' ? <Moon size={16} /> : <Sun size={16} />}
              <span>{theme === 'light' ? 'Dark mode' : 'Light mode'}</span>
            </button>
            <div className="system-status">
              <span className="status-dot" />
              System Online
            </div>

            <div className="topbar-avatar">
              {displayName.charAt(0).toUpperCase()}
            </div>
          </div>
        </header>

        <section className="content app-layout-content">
          <div className="app-page-user">
            <Blocks size={15} />
            <span>{displayName}</span>
            <span>·</span>
            <span>{role}</span>
          </div>

          <Outlet />
        </section>
      </main>
    </div>
  )
}

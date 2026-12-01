import { useEffect, useState } from 'react';
import {
  LayoutDashboard, Building2, ClipboardCheck, Radar, Briefcase, KanbanSquare,
  Wallet, Search, ChevronDown, LogOut, Activity, ArrowLeft, MailCheck, KeyRound,
} from 'lucide-react';
import { api, login, publicPost, session, setOnExpired, get } from './api.js';
import { Pill, initials, navigate, readRoute, useToast } from './ui.jsx';
import AdminDashboard from './pages/AdminDashboard.jsx';
import OrganizerDashboard from './pages/OrganizerDashboard.jsx';
import Organizations from './pages/Organizations.jsx';
import ReviewQueue from './pages/ReviewQueue.jsx';
import Crawler from './pages/Crawler.jsx';
import Opportunities from './pages/Opportunities.jsx';
import Kanban from './pages/Kanban.jsx';
import WalletPayOS from './pages/WalletPayOS.jsx';

const NAV = {
  ADMIN: [
    ['dashboard', 'Tổng quan', LayoutDashboard],
    ['organizations', 'Đơn vị tổ chức', Building2],
    ['review', 'Kiểm duyệt cơ hội', ClipboardCheck],
    ['opportunities', 'Danh mục cơ hội', Briefcase],
    ['kanban', 'Kanban hồ sơ', KanbanSquare],
    ['crawler', 'Nguồn Crawler', Radar],
    ['wallet', 'Ví & PayOS', Wallet],
  ],
  ORGANIZER: [
    ['dashboard', 'Tổng quan', LayoutDashboard],
    ['opportunities', 'Cơ hội của tôi', Briefcase],
    ['kanban', 'Kanban hồ sơ', KanbanSquare],
    ['wallet', 'Ví & PayOS', Wallet],
  ],
};
const ROLE_LABEL = { ADMIN: 'Super Admin', ORGANIZER: 'Lead Organizer' };

export default function App() {
  const [sess, setSess] = useState(session.get);
  useEffect(() => setOnExpired(() => setSess(null)), []);
  if (!sess?.user) return <Login onLogin={setSess} />;
  return <Shell sess={sess} onLogout={() => { session.clear(); setSess(null); }} />;
}

function Login({ onLogin }) {
  const toast = useToast();
  const [mode, setMode] = useState('LOGIN'); // LOGIN | FORGOT | RESET | VERIFY
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [otpCode, setOtpCode] = useState('');
  const [newPassword, setNewPassword] = useState('');
  const [ticket, setTicket] = useState(null);
  const [cooldown, setCooldown] = useState(0);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (cooldown <= 0) return undefined;
    const t = setInterval(() => setCooldown((c) => Math.max(0, c - 1)), 1000);
    return () => clearInterval(t);
  }, [cooldown]);

  const finishLogin = (data) => {
    if (!['ADMIN', 'ORGANIZER'].includes(data.user?.role)) {
      throw new Error('Cổng này chỉ dành cho Ban tổ chức và Quản trị viên.');
    }
    const s = { accessToken: data.accessToken, refreshToken: data.refreshToken, user: data.user };
    session.set(s);
    onLogin(s);
  };

  const submitLogin = async (e) => {
    e.preventDefault();
    setBusy(true); setError('');
    try {
      const data = await login(email.trim(), password);
      if (data.user?.status === 'PENDING_VERIFICATION') {
        const otpRes = await publicPost('/api/v1/auth/send-otp', {
          email: email.trim(),
          purpose: 'VERIFY_EMAIL',
        });
        setTicket(otpRes);
        setCooldown(otpRes.cooldownSeconds || 60);
        setMode('VERIFY');
        setBusy(false);
        return;
      }
      finishLogin(data);
    } catch (err) {
      setError(err.message);
      setBusy(false);
    }
  };

  const requestForgotOtp = async (e) => {
    e.preventDefault();
    setBusy(true); setError('');
    try {
      const res = await publicPost('/api/v1/auth/forgot-password', { email: email.trim() });
      setTicket(res);
      setCooldown(res.cooldownSeconds || 60);
      setMode('RESET');
    } catch (err) {
      setError(err.message);
    } finally {
      setBusy(false);
    }
  };

  const resendCurrentOtp = async () => {
    if (cooldown > 0 || busy) return;
    setBusy(true); setError('');
    try {
      const path = mode === 'VERIFY' ? '/api/v1/auth/send-otp' : '/api/v1/auth/forgot-password';
      const body = mode === 'VERIFY' ? { email: email.trim(), purpose: 'VERIFY_EMAIL' } : { email: email.trim() };
      const res = await publicPost(path, body);
      setTicket(res);
      setCooldown(res.cooldownSeconds || 60);
      toast('Đã gửi lại mã OTP tới hộp thư của bạn');
    } catch (err) {
      setError(err.message);
    } finally {
      setBusy(false);
    }
  };

  const submitResetPassword = async (e) => {
    e.preventDefault();
    setBusy(true); setError('');
    try {
      await publicPost('/api/v1/auth/reset-password', {
        email: email.trim(),
        otpCode: otpCode.trim(),
        newPassword,
      });
      toast('Đã đặt lại mật khẩu thành công. Vui lòng đăng nhập.');
      setOtpCode('');
      setNewPassword('');
      setPassword('');
      setTicket(null);
      setMode('LOGIN');
    } catch (err) {
      setError(err.message);
    } finally {
      setBusy(false);
    }
  };

  const submitVerifyEmail = async (e) => {
    e.preventDefault();
    setBusy(true); setError('');
    try {
      await publicPost('/api/v1/auth/verify-otp', {
        email: email.trim(),
        otpCode: otpCode.trim(),
        purpose: 'VERIFY_EMAIL',
      });
      const data = await login(email.trim(), password);
      finishLogin(data);
    } catch (err) {
      setError(err.message);
      setBusy(false);
    }
  };

  const isEmailChannel = ticket?.deliveryChannel === 'SMTP';

  return (
    <div className="login">
      <div className="card login-card">
        <div className="row between">
          <div className="brand" style={{ padding: 0 }}>
            <img className="brand-icon" src="/scholink-logo.png" alt="" width="36" height="36" />
            <div>
              <div className="brand-title">Scholink Portal</div>
              <div className="brand-role">Organizer &amp; Super Admin</div>
            </div>
          </div>
          {mode !== 'LOGIN' && (
            <button
              type="button"
              className="btn btn-sm btn-neutral"
              onClick={() => { setMode('LOGIN'); setError(''); setTicket(null); }}
            >
              <ArrowLeft size={14} /> Quay lại
            </button>
          )}
        </div>

        {mode === 'LOGIN' && (
          <form className="stack" style={{ gap: 16 }} onSubmit={submitLogin}>
            <div>
              <h1 className="page-title" style={{ fontSize: 22 }}>Đăng nhập</h1>
              <p className="page-sub">Dùng tài khoản Ban tổ chức hoặc Quản trị viên.</p>
            </div>
            <div className="field">
              <label htmlFor="email">Email</label>
              <input id="email" className="input" type="email" autoComplete="username" value={email} onChange={(e) => setEmail(e.target.value)} required />
            </div>
            <div className="field">
              <div className="row between">
                <label htmlFor="pw">Mật khẩu</label>
                <button
                  type="button"
                  className="muted"
                  style={{ fontSize: 12, fontWeight: 600, color: 'var(--primary)' }}
                  onClick={() => { setMode('FORGOT'); setError(''); }}
                >
                  Quên mật khẩu?
                </button>
              </div>
              <input id="pw" className="input" type="password" autoComplete="current-password" value={password} onChange={(e) => setPassword(e.target.value)} required />
            </div>
            {error && <div className="error-box">{error}</div>}
            <button className="btn btn-primary" disabled={busy}>{busy ? <span className="spinner" /> : 'Đăng nhập'}</button>
          </form>
        )}

        {mode === 'FORGOT' && (
          <form className="stack" style={{ gap: 16 }} onSubmit={requestForgotOtp}>
            <div>
              <h1 className="page-title" style={{ fontSize: 22 }}>Quên mật khẩu</h1>
              <p className="page-sub">Scholink sẽ gửi mã OTP 6 chữ số tới email quản trị của bạn.</p>
            </div>
            <div className="field">
              <label htmlFor="forgot-email">Email tài khoản</label>
              <input id="forgot-email" className="input" type="email" value={email} onChange={(e) => setEmail(e.target.value)} required autoFocus />
            </div>
            {error && <div className="error-box">{error}</div>}
            <button className="btn btn-primary" disabled={busy}>
              {busy ? <span className="spinner" /> : <><KeyRound size={15} /> Gửi mã OTP qua Email</>}
            </button>
          </form>
        )}

        {(mode === 'RESET' || mode === 'VERIFY') && (
          <form className="stack" style={{ gap: 14 }} onSubmit={mode === 'RESET' ? submitResetPassword : submitVerifyEmail}>
            <div>
              <h1 className="page-title" style={{ fontSize: 20 }}>
                {mode === 'RESET' ? 'Đặt lại mật khẩu' : 'Xác thực email bằng OTP'}
              </h1>
              <p className="page-sub">Nhập mã 6 chữ số đã gửi tới <strong>{email}</strong>.</p>
            </div>
            {ticket && (
              <div className="org-card" style={{ background: 'var(--primary-tint)', borderColor: 'rgba(79,70,229,0.2)' }}>
                <div className="row between">
                  <span className="row" style={{ fontWeight: 600, fontSize: 13, color: 'var(--primary)' }}>
                    <MailCheck size={16} />
                    {isEmailChannel ? 'Đã gửi qua Email SMTP' : 'Chế độ Dev Sandbox'}
                  </span>
                  <Pill tone="info" dot={false}>Hết hạn {Math.round((ticket.expiresInSeconds || 300) / 60)}p</Pill>
                </div>
                <div className="muted" style={{ fontSize: 12, marginTop: 6 }}>
                  {isEmailChannel
                    ? 'Kiểm tra Hộp thư đến (hoặc mục Spam / Quảng cáo) để lấy mã 6 số.'
                    : ticket.devOtpPreview
                      ? `Mã OTP dev preview: ${ticket.devOtpPreview}`
                      : 'Nhập mã OTP đã cấp.'}
                </div>
              </div>
            )}
            <div className="field">
              <label htmlFor="otp-input">Mã OTP (6 chữ số)</label>
              <input
                id="otp-input"
                className="input mono"
                maxLength={6}
                placeholder="123456"
                value={otpCode}
                onChange={(e) => setOtpCode(e.target.value.replace(/\D/g, ''))}
                required
                autoFocus
              />
            </div>
            {mode === 'RESET' && (
              <div className="field">
                <label htmlFor="new-pw">Mật khẩu mới</label>
                <input
                  id="new-pw"
                  className="input"
                  type="password"
                  minLength={8}
                  placeholder="Ít nhất 8 ký tự gồm chữ và số"
                  value={newPassword}
                  onChange={(e) => setNewPassword(e.target.value)}
                  required
                />
              </div>
            )}
            {error && <div className="error-box">{error}</div>}
            <button className="btn btn-primary" disabled={busy}>
              {busy ? <span className="spinner" /> : mode === 'RESET' ? 'Xác nhận đổi mật khẩu' : 'Xác thực & đăng nhập'}
            </button>
            <button
              type="button"
              className="btn btn-neutral btn-sm"
              disabled={busy || cooldown > 0}
              onClick={resendCurrentOtp}
            >
              {cooldown > 0 ? `Gửi lại mã sau ${cooldown}s` : 'Gửi lại mã OTP'}
            </button>
          </form>
        )}
      </div>
    </div>
  );
}

function Shell({ sess, onLogout }) {
  const { user } = sess;
  const toast = useToast();
  const [route, setRoute] = useState(readRoute);
  const [q, setQ] = useState('');
  const [menu, setMenu] = useState(false);
  const [org, setOrg] = useState(null);
  const [healthy, setHealthy] = useState(null);
  const nav = NAV[user.role] || [];

  useEffect(() => {
    const on = () => { setRoute(readRoute()); setQ(''); };
    window.addEventListener('hashchange', on);
    return () => window.removeEventListener('hashchange', on);
  }, []);

  useEffect(() => {
    if (user.organizationId) get(`/api/v1/admin/organizations/${user.organizationId}`).then((d) => setOrg(d.org)).catch(() => {});
    const ping = () => fetch('/health').then((r) => setHealthy(r.ok)).catch(() => setHealthy(false));
    ping();
    const t = setInterval(ping, 30000);
    return () => clearInterval(t);
  }, [user.organizationId]);

  const logout = async () => {
    try { await api('/api/v1/auth/logout', { method: 'POST' }); } catch { /* phiên có thể đã hết hạn */ }
    toast('Đã đăng xuất');
    onLogout();
  };

  const page = nav.some(([k]) => k === route.page) ? route.page : 'dashboard';
  const props = { user, q, params: route.params };
  const PAGES = {
    dashboard: user.role === 'ADMIN' ? AdminDashboard : OrganizerDashboard,
    organizations: Organizations,
    review: ReviewQueue,
    crawler: Crawler,
    opportunities: Opportunities,
    kanban: Kanban,
    wallet: WalletPayOS,
  };
  const Page = PAGES[page];

  return (
    <div className="shell">
      <aside className="aside">
        <div className="brand">
          <img className="brand-icon" src="/scholink-logo.png" alt="" width="36" height="36" />
          <div>
            <div className="brand-title">Scholink</div>
            <div className="brand-role">{user.role === 'ADMIN' ? 'Super Admin' : 'Organizer Portal'}</div>
          </div>
        </div>
        {user.role === 'ORGANIZER' && (
          <div className="org-card">
            <div className="overline">Đơn vị chủ quản</div>
            <div style={{ fontWeight: 600, marginTop: 6 }}>{org?.name || '—'}</div>
            <div className="mono faint" style={{ marginTop: 2 }}>#{user.organizationId}</div>
          </div>
        )}
        <nav className="nav" aria-label="Điều hướng chính">
          {nav.map(([key, label, Icon]) => (
            <button key={key} className={`nav-item ${page === key ? 'active' : ''}`} onClick={() => navigate(key)} aria-current={page === key ? 'page' : undefined}>
              <Icon size={18} /> {label}
            </button>
          ))}
        </nav>
        <div className="aside-foot">
          <div className="row between">
            <strong>{user.role === 'ADMIN' ? 'Root Engine v2.4.8' : 'Enterprise Verified v2.4'}</strong>
            <Activity size={14} color={healthy === false ? 'var(--error)' : 'var(--success)'} />
          </div>
          <div className="muted" style={{ marginTop: 4 }}>{healthy === false ? 'Gateway mất kết nối' : 'Gateway hoạt động ổn định'}</div>
          <div className="telemetry"><span style={{ width: healthy === false ? '20%' : '100%', background: healthy === false ? 'var(--error)' : undefined }} /></div>
        </div>
      </aside>

      <div className="main">
        <header className="topbar">
          <div className="search">
            <Search size={16} />
            <input className="input" placeholder="Tìm kiếm trong trang..." value={q} onChange={(e) => setQ(e.target.value)} aria-label="Tìm kiếm" />
          </div>
          <span className={`pill ${healthy === false ? 'error' : 'success'}`}>{healthy === false ? 'OFFLINE' : 'LIVE'}</span>
          <div className="spacer" />
          <div className="profile">
            <button className="profile-btn" onClick={() => setMenu((m) => !m)} aria-expanded={menu}>
              <span className="avatar">{initials(user.fullName)}</span>
              <span className="stack" style={{ textAlign: 'left', gap: 0 }}>
                <strong style={{ fontSize: 13 }}>{user.fullName}</strong>
                <span className="muted" style={{ fontSize: 12 }}>{ROLE_LABEL[user.role]}</span>
              </span>
              <ChevronDown size={16} className="faint" />
            </button>
            {menu && (
              <div className="menu" onMouseLeave={() => setMenu(false)}>
                <div style={{ padding: '8px 10px' }}>
                  <div style={{ fontWeight: 600 }}>{user.email}</div>
                  <div className="mono faint">{user.id}</div>
                </div>
                <button onClick={logout}><LogOut size={16} /> Đăng xuất</button>
              </div>
            )}
          </div>
        </header>
        <main className="content">
          <Page key={page} {...props} />
        </main>
      </div>
    </div>
  );
}

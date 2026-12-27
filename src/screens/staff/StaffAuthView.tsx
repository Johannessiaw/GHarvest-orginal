import React, { useState } from 'react';
import {
  ArrowLeft,
  CheckCircle2,
  Copy,
  Eye,
  EyeOff,
  Lock,
  ShieldCheck,
  UserCheck,
} from 'lucide-react';
import { useStaff } from '../../context/StaffContext';
import { useToast } from '../../context/ToastContext';

interface StaffAuthViewProps {
  onBackToApp: () => void;
  onEnterPreview?: () => void;
}

export const StaffAuthView: React.FC<StaffAuthViewProps> = ({ onBackToApp, onEnterPreview }) => {
  const { hasCeoAccount, claimCeoAccount, authenticateStaff } = useStaff();
  const { showToast } = useToast();

  // Login state
  const [identifier, setIdentifier] = useState('');
  const [password, setPassword] = useState('');
  const [showPass, setShowPass] = useState(false);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const [failedAttempts, setFailedAttempts] = useState(0);
  const [lockedUntil, setLockedUntil] = useState<number>(0);

  // First-run CEO setup state
  const [ceoName, setCeoName] = useState('');
  const [ceoEmail, setCeoEmail] = useState('');
  const [ceoPhone, setCeoPhone] = useState('+233 ');
  const [ceoPassword, setCeoPassword] = useState('');
  const [ceoConfirm, setCeoConfirm] = useState('');
  const [createdCeoCode, setCreatedCeoCode] = useState<string | null>(null);

  const isLocked = lockedUntil > Date.now();

  const handleLogin = async (e: React.FormEvent) => {
    e.preventDefault();
    if (isLocked) {
      const secs = Math.ceil((lockedUntil - Date.now()) / 1000);
      setError(`Too many failed attempts. Please wait ${secs}s before trying again.`);
      return;
    }
    setBusy(true);
    setError('');
    try {
      const res = await authenticateStaff(identifier, password);
      if (!res.ok) {
        const nextCount = failedAttempts + 1;
        setFailedAttempts(nextCount);
        if (nextCount >= 5) {
          setLockedUntil(Date.now() + 30_000);
          setFailedAttempts(0);
          setError('Too many failed sign-in attempts. Locked for 30 seconds.');
        } else {
          setError(res.error || 'Invalid credentials.');
        }
      } else {
        setFailedAttempts(0);
        setPassword('');
      }
    } finally {
      setBusy(false);
    }
  };

  const handleClaimCeo = async (e: React.FormEvent) => {
    e.preventDefault();
    setError('');
    if (ceoPassword.length < 8) {
      setError('Password must be at least 8 characters long.');
      return;
    }
    if (ceoPassword !== ceoConfirm) {
      setError('Passwords do not match.');
      return;
    }
    setBusy(true);
    try {
      const res = await claimCeoAccount({
        name: ceoName,
        email: ceoEmail,
        phone: ceoPhone,
        password: ceoPassword,
      });
      if (!res.ok) {
        setError(res.error || 'Could not initialize CEO account.');
      } else if (res.staffCode) {
        setCreatedCeoCode(res.staffCode);
        showToast(`CEO account initialized: ${res.staffCode}`, 'success');
      }
    } finally {
      setBusy(false);
    }
  };

  const handleCopy = async (text: string) => {
    try {
      await navigator.clipboard.writeText(text);
      showToast('Copied to clipboard.', 'success');
    } catch {
      showToast('Select and copy manually.', 'warning');
    }
  };

  return (
    <div className="flex min-h-screen flex-col bg-[#0D1218] text-[#F3F5F4] lg:flex-row">
      {/* Left Brand Column */}
      <div className="relative flex flex-col justify-between overflow-hidden border-b border-[#222C3A] bg-gradient-to-br from-[#0E3A2C] via-[#122D24] to-[#0D1218] p-8 lg:w-[44%] lg:border-b-0 lg:border-r lg:p-12">
        <div>
          <div className="flex flex-wrap items-center gap-2.5">
            <button
              type="button"
              onClick={onBackToApp}
              className="inline-flex items-center gap-2 rounded-xl border border-white/20 bg-white/10 px-3.5 py-2 text-xs font-bold text-white backdrop-blur-sm transition hover:bg-white/20"
            >
              <ArrowLeft className="h-4 w-4" />
              Open User App
            </button>
            {onEnterPreview && (
              <button
                type="button"
                onClick={onEnterPreview}
                className="inline-flex items-center gap-1.5 rounded-xl border border-[#CDA54D]/60 bg-[#CDA54D]/20 px-3.5 py-2 text-xs font-extrabold text-[#F3D892] transition hover:bg-[#CDA54D]/30"
              >
                Skip (Dev Inspect)
              </button>
            )}
          </div>

          <div className="mt-10 flex items-center gap-3.5">
            <img
              src="/assets/images/gharvestLogo.jpg"
              alt="GHarvest"
              className="h-14 w-14 rounded-2xl border-2 border-[#CDA54D]/60 object-cover shadow-xl"
            />
            <div>
              <p className="text-xs font-extrabold uppercase tracking-[0.2em] text-[#E2BE67]">
                Operations Website
              </p>
              <h1 className="text-2xl font-extrabold tracking-tight text-white">
                GHarvest Staff Portal
              </h1>
            </div>
          </div>

          <p className="mt-6 max-w-md text-sm leading-relaxed text-white/80">
            Standalone management website directly connected to the GHarvest marketplace, verification queues, order tracking, transport fleet, and community feed.
          </p>

          <div className="mt-8 space-y-3 text-xs text-white/85">
            {[
              { icon: ShieldCheck, text: 'Role-based access: CEO has full control; workers see only assigned pages.' },
              { icon: UserCheck, text: 'Verify farmer identities, inspect vehicle plates, and approve drivers live.' },
              { icon: Lock, text: 'Passwords are salted and hashed locally with Web Crypto PBKDF2.' },
            ].map((item) => (
              <div key={item.text} className="flex items-start gap-3">
                <div className="mt-0.5 flex h-7 w-7 shrink-0 items-center justify-center rounded-lg bg-[#CDA54D]/20 text-[#E2BE67]">
                  <item.icon className="h-4 w-4" />
                </div>
                <p className="leading-relaxed">{item.text}</p>
              </div>
            ))}
          </div>
        </div>

        <p className="mt-10 text-[11px] text-white/50">
          Dedicated Staff Portal URL: <span className="font-mono text-[#E2BE67]">/staff</span> • Live-synced with the User App in this browser.
        </p>
      </div>

      {/* Right Auth Card Column */}
      <div className="flex flex-1 items-center justify-center p-6 lg:p-12">
        <div className="w-full max-w-md rounded-3xl border border-[#222C3A] bg-[#151C25] p-7 shadow-2xl">
          {!hasCeoAccount ? (
            <>
              <div className="mb-5">
                <span className="inline-flex items-center gap-1.5 rounded-md bg-[#CDA54D]/15 px-2.5 py-1 text-[10px] font-extrabold uppercase tracking-wider text-[#E2BE67]">
                  First-Run Setup
                </span>
                <h2 className="mt-3 text-xl font-extrabold text-white">Create CEO Master Account</h2>
                <p className="mt-1 text-xs leading-relaxed text-[#98A6B8]">
                  No CEO account is configured yet. Claim executive access now to unlock all pages and generate passwords for workers.
                </p>
              </div>

              {error && (
                <div className="mb-4 rounded-xl border border-red-900/60 bg-red-950/50 px-3.5 py-2.5 text-xs font-semibold text-red-300">
                  {error}
                </div>
              )}

              {createdCeoCode ? (
                <div className="space-y-4 rounded-2xl border border-[#3AA775]/40 bg-[#194D3D]/20 p-4">
                  <div className="flex items-center gap-2 text-[#3AA775]">
                    <CheckCircle2 className="h-5 w-5" />
                    <span className="text-sm font-extrabold">CEO Account Created</span>
                  </div>
                  <p className="text-xs text-[#D3DCE8]">
                    Save your CEO Staff ID below:
                  </p>
                  <div className="flex items-center justify-between rounded-xl bg-[#0D1218] px-3.5 py-2.5 font-mono text-sm font-bold text-[#E2BE67]">
                    <span>{createdCeoCode}</span>
                    <button type="button" onClick={() => handleCopy(createdCeoCode)}>
                      <Copy className="h-4 w-4" />
                    </button>
                  </div>
                </div>
              ) : (
                <form onSubmit={handleClaimCeo} className="space-y-3.5">
                  <div>
                    <label className="mb-1 block text-xs font-semibold text-[#98A6B8]">
                      CEO full name
                    </label>
                    <input
                      type="text"
                      required
                      value={ceoName}
                      onChange={(e) => setCeoName(e.target.value)}
                      placeholder="e.g. Johannes Aboagye"
                      className="w-full rounded-xl border border-[#27313F] bg-[#0D1218] px-3.5 py-2.5 text-sm text-white outline-none focus:border-[#3AA775]"
                    />
                  </div>
                  <div>
                    <label className="mb-1 block text-xs font-semibold text-[#98A6B8]">
                      Work email
                    </label>
                    <input
                      type="email"
                      required
                      value={ceoEmail}
                      onChange={(e) => setCeoEmail(e.target.value)}
                      placeholder="ceo@gharvest.com"
                      className="w-full rounded-xl border border-[#27313F] bg-[#0D1218] px-3.5 py-2.5 text-sm text-white outline-none focus:border-[#3AA775]"
                    />
                  </div>
                  <div>
                    <label className="mb-1 block text-xs font-semibold text-[#98A6B8]">
                      Phone number
                    </label>
                    <input
                      type="tel"
                      value={ceoPhone}
                      onChange={(e) => setCeoPhone(e.target.value)}
                      className="w-full rounded-xl border border-[#27313F] bg-[#0D1218] px-3.5 py-2.5 text-sm text-white outline-none focus:border-[#3AA775]"
                    />
                  </div>
                  <div>
                    <label className="mb-1 block text-xs font-semibold text-[#98A6B8]">
                      Choose CEO password (min 8 chars)
                    </label>
                    <div className="relative">
                      <input
                        type={showPass ? 'text' : 'password'}
                        required
                        minLength={8}
                        value={ceoPassword}
                        onChange={(e) => setCeoPassword(e.target.value)}
                        className="w-full rounded-xl border border-[#27313F] bg-[#0D1218] px-3.5 py-2.5 pr-10 text-sm text-white outline-none focus:border-[#3AA775]"
                      />
                      <button
                        type="button"
                        onClick={() => setShowPass((v) => !v)}
                        className="absolute right-3 top-1/2 -translate-y-1/2 text-[#98A6B8]"
                      >
                        {showPass ? <EyeOff className="h-4 w-4" /> : <Eye className="h-4 w-4" />}
                      </button>
                    </div>
                  </div>
                  <div>
                    <label className="mb-1 block text-xs font-semibold text-[#98A6B8]">
                      Confirm password
                    </label>
                    <input
                      type={showPass ? 'text' : 'password'}
                      required
                      minLength={8}
                      value={ceoConfirm}
                      onChange={(e) => setCeoConfirm(e.target.value)}
                      className="w-full rounded-xl border border-[#27313F] bg-[#0D1218] px-3.5 py-2.5 text-sm text-white outline-none focus:border-[#3AA775]"
                    />
                  </div>
                  <button
                    type="submit"
                    disabled={busy}
                    className="mt-2 w-full rounded-xl bg-[#CDA54D] py-3 text-sm font-extrabold text-[#10221B] transition hover:bg-[#d9b462] disabled:opacity-50"
                  >
                    {busy ? 'Creating CEO Account...' : 'Initialize CEO Access'}
                  </button>
                </form>
              )}
            </>
          ) : (
            <>
              <div className="mb-6">
                <span className="inline-flex items-center gap-1.5 rounded-md bg-[#194D3D] px-2.5 py-1 text-[10px] font-extrabold uppercase tracking-wider text-[#E2BE67]">
                  Secure Sign In
                </span>
                <h2 className="mt-3 text-xl font-extrabold text-white">Staff Operations Sign In</h2>
                <p className="mt-1 text-xs leading-relaxed text-[#98A6B8]">
                  Enter your assigned Staff ID (or email) and password. Your role determines which pages you can access.
                </p>
              </div>

              {error && (
                <div className="mb-4 rounded-xl border border-red-900/60 bg-red-950/50 px-3.5 py-2.5 text-xs font-semibold text-red-300">
                  {error}
                </div>
              )}

              <form onSubmit={handleLogin} className="space-y-4">
                <div>
                  <label className="mb-1 block text-xs font-semibold text-[#98A6B8]">
                    Staff ID or work email
                  </label>
                  <input
                    type="text"
                    required
                    value={identifier}
                    onChange={(e) => setIdentifier(e.target.value)}
                    placeholder="GH-CEO-1234 or worker@gharvest.com"
                    autoComplete="username"
                    className="w-full rounded-xl border border-[#27313F] bg-[#0D1218] px-3.5 py-3 text-sm text-white outline-none focus:border-[#3AA775]"
                  />
                </div>
                <div>
                  <label className="mb-1 block text-xs font-semibold text-[#98A6B8]">
                    Password
                  </label>
                  <div className="relative">
                    <input
                      type={showPass ? 'text' : 'password'}
                      required
                      value={password}
                      onChange={(e) => setPassword(e.target.value)}
                      placeholder="Enter your password"
                      autoComplete="current-password"
                      className="w-full rounded-xl border border-[#27313F] bg-[#0D1218] px-3.5 py-3 pr-10 text-sm text-white outline-none focus:border-[#3AA775]"
                    />
                    <button
                      type="button"
                      onClick={() => setShowPass((v) => !v)}
                      className="absolute right-3 top-1/2 -translate-y-1/2 text-[#98A6B8]"
                    >
                      {showPass ? <EyeOff className="h-4 w-4" /> : <Eye className="h-4 w-4" />}
                    </button>
                  </div>
                </div>

                <button
                  type="submit"
                  disabled={busy || isLocked}
                  className="w-full rounded-xl bg-[#3AA775] py-3 text-sm font-extrabold text-[#090B0A] transition hover:bg-[#55B98A] disabled:opacity-50"
                >
                  {busy ? 'Verifying...' : 'Sign In to Staff Portal'}
                </button>
              </form>
            </>
          )}

          {onEnterPreview && (
            <div className="mt-5 border-t border-[#222C3A] pt-4 text-center">
              <button
                type="button"
                onClick={onEnterPreview}
                className="w-full rounded-xl border border-dashed border-[#CDA54D]/50 bg-[#CDA54D]/10 py-2.5 text-xs font-bold text-[#F3D892] transition hover:bg-[#CDA54D]/20"
              >
                Skip sign-in to inspect staff site (Temp Dev)
              </button>
              <p className="mt-1.5 text-[10px] text-[#64748B]">
                Temporary preview button — remove after development before launch.
              </p>
            </div>
          )}
        </div>
      </div>
    </div>
  );
};

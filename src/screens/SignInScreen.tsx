import React, { useState } from 'react';
import { ArrowLeft, Mail, Phone, ShieldCheck, UserPlus } from 'lucide-react';
import { useAuth } from '../context/AuthContext';
import { useToast } from '../context/ToastContext';

type AuthMode = 'main' | 'phone' | 'otp' | 'google' | 'create';

interface SignInScreenProps {
  onSuccess: () => void;
  onOpenStaffPortal: () => void;
}

export const SignInScreen: React.FC<SignInScreenProps> = ({ onSuccess, onOpenStaffPortal }) => {
  const { signInAsGuest, signInWithPhone, signInWithGoogle, createAccount } = useAuth();
  const { showToast } = useToast();

  const [mode, setMode] = useState<AuthMode>('main');
  const [phone, setPhone] = useState('+233 ');
  const [otp, setOtp] = useState('');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [name, setName] = useState('');
  const [error, setError] = useState('');

  const handleSkip = () => {
    signInAsGuest();
    onSuccess();
  };

  const handlePhoneSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (phone.replace(/[^0-9]/g, '').length < 9) {
      setError('Enter a valid Ghanaian phone number.');
      return;
    }
    setError('');
    setMode('otp');
    showToast('Standalone mode: enter any 6-digit code to continue.', 'info');
  };

  const handleOtpSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (otp.trim().length < 4) {
      setError('Enter the verification code.');
      return;
    }
    signInWithPhone(phone);
    onSuccess();
  };

  const handleGoogleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (!email.includes('@')) {
      setError('Enter a valid email address.');
      return;
    }
    signInWithGoogle(email);
    onSuccess();
  };

  const handleCreateSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (!name.trim()) {
      setError('Enter your full name.');
      return;
    }
    if (!email.includes('@')) {
      setError('Enter a valid email address.');
      return;
    }
    if (password.length < 6) {
      setError('Password must be at least 6 characters.');
      return;
    }
    createAccount(name, email);
    onSuccess();
  };

  return (
    <div className="flex min-h-screen w-full flex-col bg-gradient-to-b from-[#194D3D] via-[#0E3A2C] to-[#0A251C] text-white">
      <div className="mx-auto flex w-full max-w-md items-center justify-between px-5 pt-5">
        {mode !== 'main' ? (
          <button
            type="button"
            onClick={() => {
              setMode('main');
              setError('');
            }}
            className="inline-flex items-center gap-1.5 rounded-xl bg-white/10 px-3 py-2 text-xs font-semibold hover:bg-white/20"
          >
            <ArrowLeft className="h-4 w-4" /> Back
          </button>
        ) : (
          <button
            type="button"
            onClick={handleSkip}
            className="rounded-xl bg-white/10 px-3.5 py-2 text-xs font-semibold text-white/95 hover:bg-white/20"
          >
            Skip
          </button>
        )}

        <button
          type="button"
          onClick={onOpenStaffPortal}
          className="inline-flex items-center gap-1.5 rounded-xl border border-[#CDA54D]/60 bg-[#CDA54D]/15 px-3 py-2 text-xs font-bold text-[#F3D892] hover:bg-[#CDA54D]/25"
        >
          <ShieldCheck className="h-4 w-4" />
          Staff website
        </button>
      </div>

      <div className="mx-auto flex w-full max-w-md flex-1 flex-col justify-center px-6 py-8">
        <div className="mb-8 text-center">
          <div className="mx-auto mb-4 flex h-20 w-20 items-center justify-center rounded-3xl bg-white p-1.5 shadow-xl">
            <img
              src="/assets/images/gharvestLogo.jpg"
              alt="GHarvest"
              className="h-full w-full rounded-2xl object-cover"
            />
          </div>
          <h1 className="text-3xl font-extrabold tracking-tight">GHarvest</h1>
          <p className="mt-2 text-sm text-white/80">
            Buy fresh produce, connect with growers, and book farm transport across Ghana.
          </p>
        </div>

        <div className="rounded-3xl bg-white p-6 text-[#10221B] shadow-2xl dark:bg-[#171B19] dark:text-[#F3F5F4]">
          {error && (
            <div className="mb-4 rounded-xl border border-red-200 bg-red-50 px-3.5 py-2.5 text-xs font-semibold text-red-700 dark:border-red-900/50 dark:bg-red-950/50 dark:text-red-300">
              {error}
            </div>
          )}

          {mode === 'main' && (
            <div className="space-y-3">
              <p className="mb-4 text-center text-xs leading-relaxed text-[#52665A] dark:text-[#AEB7B2]">
                Standalone local mode: profiles and orders are saved directly on this device.
              </p>

              <button
                type="button"
                onClick={() => setMode('phone')}
                className="flex w-full items-center justify-center gap-2.5 rounded-2xl bg-[#194D3D] px-4 py-3.5 text-sm font-bold text-white transition hover:bg-[#0E3A2C] dark:bg-[#3AA775] dark:text-[#090B0A]"
              >
                <Phone className="h-4 w-4" />
                Sign in with mobile phone
              </button>

              <button
                type="button"
                onClick={() => setMode('google')}
                className="flex w-full items-center justify-center gap-2.5 rounded-2xl border border-[#DAE2DB] bg-white px-4 py-3.5 text-sm font-bold text-[#10221B] transition hover:bg-[#F5F7F5] dark:border-[#303734] dark:bg-[#111A16] dark:text-[#F3F5F4]"
              >
                <Mail className="h-4 w-4 text-[#CDA54D]" />
                Continue with Google
              </button>

              <button
                type="button"
                onClick={() => setMode('create')}
                className="flex w-full items-center justify-center gap-2.5 rounded-2xl bg-[#CDA54D]/20 px-4 py-3.5 text-sm font-bold text-[#10221B] transition hover:bg-[#CDA54D]/30 dark:text-[#F3D892]"
              >
                <UserPlus className="h-4 w-4" />
                Create an account
              </button>
            </div>
          )}

          {mode === 'phone' && (
            <form onSubmit={handlePhoneSubmit} className="space-y-4">
              <h2 className="text-lg font-extrabold">Mobile phone sign in</h2>
              <div>
                <label className="mb-1 block text-xs font-semibold text-[#52665A] dark:text-[#AEB7B2]">
                  Phone number
                </label>
                <input
                  type="tel"
                  value={phone}
                  onChange={(e) => setPhone(e.target.value)}
                  className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3.5 py-3 text-sm outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#111A16]"
                  placeholder="+233 24 000 0000"
                />
              </div>
              <button
                type="submit"
                className="w-full rounded-2xl bg-[#194D3D] py-3.5 text-sm font-bold text-white hover:bg-[#0E3A2C] dark:bg-[#3AA775] dark:text-[#090B0A]"
              >
                Send verification code
              </button>
            </form>
          )}

          {mode === 'otp' && (
            <form onSubmit={handleOtpSubmit} className="space-y-4">
              <h2 className="text-lg font-extrabold">Enter code</h2>
              <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">
                Local sign-in preview for {phone}. Enter any 4–6 digit code.
              </p>
              <input
                type="text"
                inputMode="numeric"
                value={otp}
                onChange={(e) => setOtp(e.target.value)}
                className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3.5 py-3 text-center text-lg font-bold tracking-[0.35em] outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#111A16]"
                placeholder="123456"
              />
              <button
                type="submit"
                className="w-full rounded-2xl bg-[#194D3D] py-3.5 text-sm font-bold text-white hover:bg-[#0E3A2C] dark:bg-[#3AA775] dark:text-[#090B0A]"
              >
                Verify & continue
              </button>
            </form>
          )}

          {mode === 'google' && (
            <form onSubmit={handleGoogleSubmit} className="space-y-4">
              <h2 className="text-lg font-extrabold">Continue with Google</h2>
              <div>
                <label className="mb-1 block text-xs font-semibold text-[#52665A] dark:text-[#AEB7B2]">
                  Email address
                </label>
                <input
                  type="email"
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3.5 py-3 text-sm outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#111A16]"
                  placeholder="you@example.com"
                />
              </div>
              <div>
                <label className="mb-1 block text-xs font-semibold text-[#52665A] dark:text-[#AEB7B2]">
                  Password (optional in local mode)
                </label>
                <input
                  type="password"
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3.5 py-3 text-sm outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#111A16]"
                  placeholder="••••••••"
                />
              </div>
              <button
                type="submit"
                className="w-full rounded-2xl bg-[#194D3D] py-3.5 text-sm font-bold text-white hover:bg-[#0E3A2C] dark:bg-[#3AA775] dark:text-[#090B0A]"
              >
                Continue
              </button>
            </form>
          )}

          {mode === 'create' && (
            <form onSubmit={handleCreateSubmit} className="space-y-3.5">
              <h2 className="text-lg font-extrabold">Create an account</h2>
              <input
                type="text"
                value={name}
                onChange={(e) => setName(e.target.value)}
                placeholder="Full name"
                className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3.5 py-3 text-sm outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#111A16]"
              />
              <input
                type="email"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                placeholder="Email address"
                className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3.5 py-3 text-sm outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#111A16]"
              />
              <input
                type="password"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                placeholder="Password (min. 6 characters)"
                className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3.5 py-3 text-sm outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#111A16]"
              />
              <button
                type="submit"
                className="w-full rounded-2xl bg-[#194D3D] py-3.5 text-sm font-bold text-white hover:bg-[#0E3A2C] dark:bg-[#3AA775] dark:text-[#090B0A]"
              >
                Create account
              </button>
            </form>
          )}
        </div>
      </div>
    </div>
  );
};

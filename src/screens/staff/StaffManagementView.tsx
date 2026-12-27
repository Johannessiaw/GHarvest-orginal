import React, { useState } from 'react';
import {
  CheckCircle2,
  Copy,
  KeyRound,
  RefreshCw,
  ShieldAlert,
  Trash2,
  UserCheck,
  UserPlus,
  UserX,
  X,
} from 'lucide-react';
import {
  CEO_ALL_PERMISSIONS,
  generateStrongPassword,
  PERMISSION_LABELS,
  WORKER_DEFAULT_PERMISSIONS,
  type StaffPermission,
  type StaffRole,
} from '../../lib/staffCrypto';
import { useStaff } from '../../context/StaffContext';
import { useToast } from '../../context/ToastContext';

const ASSIGNABLE_PERMISSIONS: StaffPermission[] = [
  'verify_users',
  'verify_drivers',
  'notifications',
  'buyer_assist',
  'seller_assist',
  'order_tracking',
  'market_moderation',
  'content_manager',
  'dashboard',
  'audit_logs',
];

export const StaffManagementView: React.FC = () => {
  const {
    staffAccounts,
    activeStaffSession,
    createWorkerAccount,
    resetStaffPassword,
    updateStaffPermissions,
    toggleStaffAccountActive,
    deleteStaffAccount,
  } = useStaff();
  const { showToast } = useToast();

  // Onboarding form
  const [name, setName] = useState('');
  const [email, setEmail] = useState('');
  const [phone, setPhone] = useState('+233 ');
  const [department, setDepartment] = useState('Verification & Support');
  const [role, setRole] = useState<StaffRole>('worker');
  const [permissions, setPermissions] = useState<StaffPermission[]>([...WORKER_DEFAULT_PERMISSIONS]);
  const [previewPassword, setPreviewPassword] = useState<string>(() => generateStrongPassword());
  const [creating, setCreating] = useState(false);

  // One-time credential reveal modal
  const [revealed, setRevealed] = useState<{
    name: string;
    email: string;
    staffCode: string;
    role: string;
    password: string;
  } | null>(null);

  // Permission editor modal
  const [editingAccountId, setEditingAccountId] = useState<string | null>(null);

  const togglePermission = (perm: StaffPermission) => {
    setPermissions((prev) =>
      prev.includes(perm) ? prev.filter((p) => p !== perm) : [...prev, perm]
    );
  };

  const handleCopy = async (text: string, label: string) => {
    try {
      await navigator.clipboard.writeText(text);
      showToast(`${label} copied to clipboard.`, 'success');
    } catch {
      showToast('Select and copy manually.', 'warning');
    }
  };

  const handleCreate = async (e: React.FormEvent) => {
    e.preventDefault();
    setCreating(true);
    try {
      const res = await createWorkerAccount({
        name,
        email,
        phone,
        department,
        role,
        permissions: role === 'ceo' ? [...CEO_ALL_PERMISSIONS] : permissions,
        customPassword: previewPassword,
      });
      if ('error' in res) {
        showToast(res.error, 'warning');
      } else {
        setRevealed({
          name: res.account.name,
          email: res.account.email,
          staffCode: res.account.staffCode,
          role: res.account.role.toUpperCase(),
          password: res.oneTimePassword,
        });
        setName('');
        setEmail('');
        setPhone('+233 ');
        setPreviewPassword(generateStrongPassword());
        setPermissions([...WORKER_DEFAULT_PERMISSIONS]);
        showToast(`Created account ${res.account.staffCode}.`, 'success');
      }
    } finally {
      setCreating(false);
    }
  };

  const handleReset = async (accountId: string, staffName: string, staffEmail: string, staffRole: string) => {
    const res = await resetStaffPassword(accountId);
    if (!res.ok || !res.oneTimePassword || !res.staffCode) {
      showToast(res.error || 'Could not reset password.', 'warning');
      return;
    }
    setRevealed({
      name: staffName,
      email: staffEmail,
      staffCode: res.staffCode,
      role: staffRole.toUpperCase(),
      password: res.oneTimePassword,
    });
    showToast(`Generated a new password for ${staffName}.`, 'success');
  };

  const editingAccount = staffAccounts.find((a) => a.id === editingAccountId) || null;

  return (
    <div className="space-y-6">
      {/* Onboard New Employee + Password Generator */}
      <form
        onSubmit={handleCreate}
        className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-6"
      >
        <div className="mb-5 flex flex-wrap items-center justify-between gap-2">
          <div>
            <h2 className="flex items-center gap-2 text-base font-extrabold text-white">
              <UserPlus className="h-5 w-5 text-[#E2BE67]" />
              Hire Staff &amp; Generate Password
            </h2>
            <p className="mt-0.5 text-xs text-[#98A6B8]">
              Assign role access below. Generated passwords are stored only as salted hashes—share them once with the employee.
            </p>
          </div>
          <span className="rounded-md bg-[#CDA54D]/15 px-2.5 py-1 text-[10px] font-extrabold uppercase tracking-wider text-[#E2BE67]">
            CEO Only
          </span>
        </div>

        <div className="grid grid-cols-1 gap-4 md:grid-cols-2 lg:grid-cols-3">
          <div>
            <label className="mb-1 block text-xs font-semibold text-[#98A6B8]">Full name</label>
            <input
              type="text"
              required
              value={name}
              onChange={(e) => setName(e.target.value)}
              placeholder="e.g. Akosua Boateng"
              className="w-full rounded-xl border border-[#27313F] bg-[#11161D] px-3.5 py-2.5 text-sm text-white outline-none focus:border-[#3AA775]"
            />
          </div>
          <div>
            <label className="mb-1 block text-xs font-semibold text-[#98A6B8]">Email address</label>
            <input
              type="email"
              required
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              placeholder="akosua@gharvest.com"
              className="w-full rounded-xl border border-[#27313F] bg-[#11161D] px-3.5 py-2.5 text-sm text-white outline-none focus:border-[#3AA775]"
            />
          </div>
          <div>
            <label className="mb-1 block text-xs font-semibold text-[#98A6B8]">Phone number</label>
            <input
              type="tel"
              value={phone}
              onChange={(e) => setPhone(e.target.value)}
              className="w-full rounded-xl border border-[#27313F] bg-[#11161D] px-3.5 py-2.5 text-sm text-white outline-none focus:border-[#3AA775]"
            />
          </div>
          <div>
            <label className="mb-1 block text-xs font-semibold text-[#98A6B8]">Department</label>
            <input
              type="text"
              value={department}
              onChange={(e) => setDepartment(e.target.value)}
              placeholder="Verification & Support"
              className="w-full rounded-xl border border-[#27313F] bg-[#11161D] px-3.5 py-2.5 text-sm text-white outline-none focus:border-[#3AA775]"
            />
          </div>
          <div>
            <label className="mb-1 block text-xs font-semibold text-[#98A6B8]">Access role</label>
            <select
              value={role}
              onChange={(e) => {
                const next = e.target.value as StaffRole;
                setRole(next);
                setPermissions(
                  next === 'ceo' ? [...CEO_ALL_PERMISSIONS] : [...WORKER_DEFAULT_PERMISSIONS]
                );
              }}
              className="w-full rounded-xl border border-[#27313F] bg-[#11161D] px-3.5 py-2.5 text-sm text-white outline-none focus:border-[#3AA775]"
            >
              <option value="worker">Normal Worker (Restricted)</option>
              <option value="ceo">Executive / CEO (Full Access)</option>
            </select>
          </div>
          <div>
            <label className="mb-1 block text-xs font-semibold text-[#98A6B8]">
              Generated Password
            </label>
            <div className="flex gap-1.5">
              <input
                type="text"
                required
                minLength={8}
                value={previewPassword}
                onChange={(e) => setPreviewPassword(e.target.value)}
                className="min-w-0 flex-1 rounded-xl border border-[#27313F] bg-[#11161D] px-3 py-2.5 font-mono text-xs font-bold text-[#E2BE67] outline-none"
              />
              <button
                type="button"
                onClick={() => setPreviewPassword(generateStrongPassword())}
                className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border border-[#27313F] bg-[#11161D] text-[#3AA775] hover:bg-[#194D3D]/30"
                title="Generate new strong password"
                aria-label="Generate new password"
              >
                <RefreshCw className="h-4 w-4" />
              </button>
              <button
                type="button"
                onClick={() => handleCopy(previewPassword, 'Password')}
                className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border border-[#27313F] bg-[#11161D] text-[#D3DCE8] hover:bg-[#27313F]"
                title="Copy password"
                aria-label="Copy password"
              >
                <Copy className="h-4 w-4" />
              </button>
            </div>
          </div>
        </div>

        {/* Permission Checkboxes for Worker Role */}
        {role === 'worker' && (
          <div className="mt-5">
            <p className="mb-2.5 text-xs font-bold uppercase tracking-wider text-[#98A6B8]">
              Allowed Pages for this Worker ({permissions.length} selected)
            </p>
            <div className="grid grid-cols-1 gap-2 sm:grid-cols-2 lg:grid-cols-3">
              {ASSIGNABLE_PERMISSIONS.map((perm) => {
                const checked = permissions.includes(perm);
                return (
                  <label
                    key={perm}
                    className={`flex cursor-pointer items-start gap-2.5 rounded-xl border p-3 transition ${
                      checked
                        ? 'border-[#3AA775]/60 bg-[#194D3D]/25'
                        : 'border-[#27313F] bg-[#11161D]'
                    }`}
                  >
                    <input
                      type="checkbox"
                      checked={checked}
                      onChange={() => togglePermission(perm)}
                      className="mt-0.5 h-4 w-4 accent-[#3AA775]"
                    />
                    <div>
                      <p className="text-xs font-bold text-white">
                        {PERMISSION_LABELS[perm].label}
                      </p>
                      <p className="text-[11px] text-[#98A6B8]">
                        {PERMISSION_LABELS[perm].description}
                      </p>
                    </div>
                  </label>
                );
              })}
            </div>
            <p className="mt-2 flex items-center gap-1.5 text-[11px] text-[#E2BE67]">
              <ShieldAlert className="h-3.5 w-3.5" />
              Workers can never access Staff Management &amp; Password Generation unless promoted to CEO.
            </p>
          </div>
        )}

        <div className="mt-5 flex justify-end">
          <button
            type="submit"
            disabled={creating}
            className="inline-flex items-center gap-2 rounded-xl bg-[#3AA775] px-5 py-2.5 text-xs font-extrabold text-[#090B0A] hover:bg-[#55B98A] disabled:opacity-50"
          >
            <KeyRound className="h-4 w-4" />
            {creating ? 'Creating Account...' : 'Create Account & Save Credentials'}
          </button>
        </div>
      </form>

      {/* Active Staff Directory */}
      <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-6">
        <h3 className="mb-4 text-sm font-extrabold text-white">
          Staff Directory ({staffAccounts.length})
        </h3>
        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs">
            <thead className="border-b border-[#27313F] text-[#98A6B8]">
              <tr>
                <th className="py-2.5 pr-4">Employee</th>
                <th className="py-2.5 pr-4">Staff ID</th>
                <th className="py-2.5 pr-4">Role</th>
                <th className="py-2.5 pr-4">Pages</th>
                <th className="py-2.5 pr-4">Status</th>
                <th className="py-2.5 text-right">Actions</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#27313F]/70">
              {staffAccounts.map((acc) => {
                const isSelf = acc.id === activeStaffSession?.accountId;
                return (
                  <tr key={acc.id}>
                    <td className="py-3 pr-4">
                      <p className="font-bold text-white">{acc.name}</p>
                      <p className="text-[11px] text-[#98A6B8]">
                        {acc.email} • {acc.department}
                      </p>
                    </td>
                    <td className="py-3 pr-4 font-mono font-bold text-[#E2BE67]">
                      {acc.staffCode}
                    </td>
                    <td className="py-3 pr-4">
                      <span
                        className={`rounded-md px-2 py-0.5 text-[10px] font-extrabold uppercase ${
                          acc.role === 'ceo'
                            ? 'bg-[#CDA54D]/20 text-[#E2BE67]'
                            : 'bg-[#194D3D]/50 text-[#3AA775]'
                        }`}
                      >
                        {acc.role}
                      </span>
                    </td>
                    <td className="py-3 pr-4 text-[#D3DCE8]">
                      {acc.role === 'ceo' ? 'All pages' : `${acc.permissions.length} allowed`}
                    </td>
                    <td className="py-3 pr-4">
                      <span
                        className={`rounded-md px-2 py-0.5 text-[10px] font-bold ${
                          acc.active
                            ? 'bg-emerald-950/70 text-emerald-300'
                            : 'bg-red-950/70 text-red-300'
                        }`}
                      >
                        {acc.active ? 'Active' : 'Suspended'}
                      </span>
                    </td>
                    <td className="py-3 text-right">
                      <div className="inline-flex items-center gap-1.5">
                        {acc.role !== 'ceo' && (
                          <button
                            type="button"
                            onClick={() => setEditingAccountId(acc.id)}
                            className="rounded-lg border border-[#27313F] bg-[#11161D] px-2.5 py-1.5 text-[11px] font-bold text-[#D3DCE8] hover:border-[#3AA775]"
                          >
                            Access
                          </button>
                        )}
                        <button
                          type="button"
                          onClick={() => handleReset(acc.id, acc.name, acc.email, acc.role)}
                          className="inline-flex items-center gap-1 rounded-lg border border-[#27313F] bg-[#11161D] px-2.5 py-1.5 text-[11px] font-bold text-[#E2BE67] hover:border-[#CDA54D]"
                          title="Generate new password"
                        >
                          <KeyRound className="h-3 w-3" />
                          Reset
                        </button>
                        {!isSelf && (
                          <>
                            <button
                              type="button"
                              onClick={() => toggleStaffAccountActive(acc.id)}
                              className="rounded-lg border border-[#27313F] bg-[#11161D] p-1.5 text-[#D3DCE8] hover:border-[#CDA54D]"
                              title={acc.active ? 'Suspend account' : 'Reactivate account'}
                            >
                              {acc.active ? (
                                <UserX className="h-3.5 w-3.5 text-amber-400" />
                              ) : (
                                <UserCheck className="h-3.5 w-3.5 text-emerald-400" />
                              )}
                            </button>
                            <button
                              type="button"
                              onClick={() => {
                                const res = deleteStaffAccount(acc.id);
                                if (!res.ok) showToast(res.error || 'Could not remove.', 'warning');
                                else showToast(`Removed ${acc.name}.`, 'info');
                              }}
                              className="rounded-lg border border-red-900/60 bg-red-950/30 p-1.5 text-red-300 hover:bg-red-950/60"
                              title="Remove account"
                            >
                              <Trash2 className="h-3.5 w-3.5" />
                            </button>
                          </>
                        )}
                      </div>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </div>

      {/* One-time Credentials Reveal Modal */}
      {revealed && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4">
          <div className="w-full max-w-md rounded-3xl border border-[#3AA775]/50 bg-[#151C25] p-6 shadow-2xl">
            <div className="flex items-start justify-between">
              <div className="flex items-center gap-2 text-[#3AA775]">
                <CheckCircle2 className="h-5 w-5" />
                <h3 className="text-base font-extrabold text-white">One-Time Credentials</h3>
              </div>
              <button
                type="button"
                onClick={() => setRevealed(null)}
                className="rounded-lg p-1 text-[#98A6B8]"
              >
                <X className="h-5 w-5" />
              </button>
            </div>
            <p className="mt-2 text-xs leading-relaxed text-[#98A6B8]">
              Copy and share these credentials securely with <span className="font-bold text-white">{revealed.name}</span>. For security, this password will <span className="font-bold text-[#E2BE67]">not</span> be shown again after you close this box.
            </p>
            <div className="mt-4 space-y-2.5 rounded-2xl border border-[#27313F] bg-[#0D1218] p-4 font-mono text-xs">
              <div className="flex items-center justify-between">
                <span className="text-[#98A6B8]">Portal URL:</span>
                <span className="font-bold text-white">/staff</span>
              </div>
              <div className="flex items-center justify-between">
                <span className="text-[#98A6B8]">Staff ID:</span>
                <span className="font-bold text-[#E2BE67]">{revealed.staffCode}</span>
              </div>
              <div className="flex items-center justify-between">
                <span className="text-[#98A6B8]">Role:</span>
                <span className="font-bold text-[#3AA775]">{revealed.role}</span>
              </div>
              <div className="flex items-center justify-between border-t border-[#27313F] pt-2.5">
                <span className="text-[#98A6B8]">Password:</span>
                <span className="font-bold text-white">{revealed.password}</span>
              </div>
            </div>
            <div className="mt-4 flex gap-2">
              <button
                type="button"
                onClick={() =>
                  handleCopy(
                    `GHarvest Staff Portal\nURL: ${window.location.origin}/staff\nName: ${revealed.name}\nStaff ID: ${revealed.staffCode}\nEmail: ${revealed.email}\nPassword: ${revealed.password}`,
                    'Credentials'
                  )
                }
                className="inline-flex flex-1 items-center justify-center gap-2 rounded-xl bg-[#CDA54D] py-2.5 text-xs font-extrabold text-[#10221B]"
              >
                <Copy className="h-4 w-4" />
                Copy All Credentials
              </button>
              <button
                type="button"
                onClick={() => setRevealed(null)}
                className="rounded-xl bg-[#1A222D] px-4 py-2.5 text-xs font-bold text-white"
              >
                Done
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Edit Worker Permissions Modal */}
      {editingAccount && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4">
          <div className="w-full max-w-lg rounded-3xl border border-[#27313F] bg-[#151C25] p-6 shadow-2xl">
            <div className="mb-4 flex items-center justify-between">
              <div>
                <h3 className="text-base font-extrabold text-white">
                  Edit Access • {editingAccount.name}
                </h3>
                <p className="text-xs text-[#98A6B8]">{editingAccount.staffCode}</p>
              </div>
              <button
                type="button"
                onClick={() => setEditingAccountId(null)}
                className="rounded-lg p-1 text-[#98A6B8]"
              >
                <X className="h-5 w-5" />
              </button>
            </div>
            <div className="grid grid-cols-1 gap-2 sm:grid-cols-2">
              {ASSIGNABLE_PERMISSIONS.map((perm) => {
                const checked = editingAccount.permissions.includes(perm);
                return (
                  <label
                    key={perm}
                    className={`flex cursor-pointer items-center gap-2.5 rounded-xl border p-2.5 text-xs ${
                      checked
                        ? 'border-[#3AA775]/60 bg-[#194D3D]/25 text-white'
                        : 'border-[#27313F] bg-[#0D1218] text-[#98A6B8]'
                    }`}
                  >
                    <input
                      type="checkbox"
                      checked={checked}
                      onChange={() => {
                        const next = checked
                          ? (editingAccount.permissions.filter((p) => p !== perm) as StaffPermission[])
                          : ([...editingAccount.permissions, perm] as StaffPermission[]);
                        updateStaffPermissions(editingAccount.id, next);
                      }}
                      className="h-4 w-4 accent-[#3AA775]"
                    />
                    <span className="font-bold">{PERMISSION_LABELS[perm].label}</span>
                  </label>
                );
              })}
            </div>
            <button
              type="button"
              onClick={() => {
                setEditingAccountId(null);
                showToast('Worker access updated.', 'success');
              }}
              className="mt-5 w-full rounded-xl bg-[#3AA775] py-2.5 text-xs font-extrabold text-[#090B0A]"
            >
              Done
            </button>
          </div>
        </div>
      )}
    </div>
  );
};

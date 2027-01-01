import React, { createContext, useCallback, useContext, useEffect, useState } from 'react';
import {
  VerificationStatus,
  type AppNotification,
  type AuditLogEntry,
  type CommentItem,
  type CommunityPost,
  type ConversationThread,
  type OutbreakItem,
  type StaffAccount,
  type StaffContentEntry,
  type StaffTransportRequest,
  type StaffVerificationRequest,
  type TrendingItem,
} from '../types';
import {
  INITIAL_CONVERSATIONS,
  INITIAL_NOTIFICATIONS,
} from '../data/catalog';
import {
  CEO_ALL_PERMISSIONS,
  generateSaltHex,
  generateStaffCode,
  generateStrongPassword,
  hashPassword,
  verifyPasswordHash,
  WORKER_DEFAULT_PERMISSIONS,
  type StaffPermission,
  type StaffRole,
} from '../lib/staffCrypto';
import { readStorage, writeStorage } from '../lib/storage';

const POSTS_KEY = 'gharvest_community_posts';
const NOTIFS_KEY = 'gharvest_notifications';
const CONVS_KEY = 'gharvest_conversations';
const STAFF_CONTENT_KEY = 'gharvest_staff_content';
const VERIF_STATUS_KEY = 'gharvest_verification_status';
const VERIF_REQ_KEY = 'gharvest_verification_requests';
const TRANSPORT_REQ_KEY = 'gharvest_transport_requests';
const DRIVER_REG_KEY = 'gharvest_driver_registered';
const STAFF_ACCOUNTS_KEY = 'gharvest_staff_accounts';
const AUDIT_LOGS_KEY = 'gharvest_audit_logs';
const SAMPLE_COMMUNITY_POST_IDS = new Set(['post-1', 'post-2', 'post-3']);

export interface ActiveStaffSession {
  accountId: string;
  staffCode: string;
  name: string;
  email: string;
  department: string;
  role: StaffRole;
  permissions: StaffPermission[];
  mustChangePassword: boolean;
  isPreview?: boolean;
}

export interface CreatedStaffCredentials {
  account: StaffAccount;
  oneTimePassword: string;
}

interface StaffContextValue {
  posts: CommunityPost[];
  notifications: AppNotification[];
  unreadNotifCount: number;
  conversations: ConversationThread[];
  staffContent: StaffContentEntry[];
  trendingItems: TrendingItem[];
  outbreaks: OutbreakItem[];
  sellerDrafts: StaffContentEntry[];
  verificationStatus: VerificationStatus;
  verificationRequests: StaffVerificationRequest[];
  transportRequests: StaffTransportRequest[];
  isDriverRegistered: boolean;

  // Staff Accounts, RBAC & Audit Logs (session held in memory only)
  staffAccounts: StaffAccount[];
  hasCeoAccount: boolean;
  activeStaffSession: ActiveStaffSession | null;
  auditLogs: AuditLogEntry[];
  hasPermission: (perm: StaffPermission) => boolean;
  claimCeoAccount: (input: {
    name: string;
    email: string;
    phone: string;
    password: string;
  }) => Promise<{ ok: boolean; error?: string; staffCode?: string }>;
  authenticateStaff: (
    identifier: string,
    password: string
  ) => Promise<{ ok: boolean; error?: string }>;
  signOutStaff: () => void;
  enterPreviewSession: () => void;
  createWorkerAccount: (input: {
    name: string;
    email: string;
    phone: string;
    department: string;
    role: StaffRole;
    permissions?: StaffPermission[];
    customPassword?: string;
  }) => Promise<CreatedStaffCredentials | { error: string }>;
  resetStaffPassword: (
    accountId: string
  ) => Promise<{ ok: boolean; oneTimePassword?: string; staffCode?: string; error?: string }>;
  updateStaffPermissions: (accountId: string, permissions: StaffPermission[]) => void;
  toggleStaffAccountActive: (accountId: string) => void;
  deleteStaffAccount: (accountId: string) => { ok: boolean; error?: string };
  changeOwnPassword: (
    currentPassword: string,
    newPassword: string
  ) => Promise<{ ok: boolean; error?: string }>;
  logAudit: (action: string, target: string, detail: string) => void;

  // App Content & Operations
  addPost: (author: string, role: string, body: string, imageUrl?: string, isStaffPost?: boolean) => void;
  deletePost: (postId: string) => void;
  toggleReaction: (postId: string, emoji: string) => void;
  addComment: (postId: string, author: string, text: string, parentId?: string) => void;

  addNotification: (
    title: string,
    body: string,
    category?: AppNotification['category'],
    author?: string,
    targetUserEmail?: string
  ) => void;
  markAllNotificationsRead: () => void;
  markNotificationRead: (id: string) => void;

  sendMessage: (convId: string, text: string) => void;

  addStaffContent: (entry: Omit<StaffContentEntry, 'id' | 'createdAt'>) => void;
  deleteStaffContent: (id: string) => void;

  submitVerification: (req: Omit<StaffVerificationRequest, 'id' | 'submittedAt' | 'status'>) => void;
  approveVerification: (id: string, note?: string) => void;
  rejectVerification: (id: string, note?: string) => void;

  addTransportRequest: (req: Omit<StaffTransportRequest, 'id' | 'submittedAt' | 'verified'>) => void;
  verifyTransportRequest: (id: string) => void;
  rejectTransportRequest: (id: string) => void;
}

const StaffContext = createContext<StaffContextValue | null>(null);

export const StaffProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [posts, setPosts] = useState<CommunityPost[]>(() =>
    readStorage<CommunityPost[]>(POSTS_KEY, []).filter(
      (post) => !SAMPLE_COMMUNITY_POST_IDS.has(post.id)
    )
  );
  const [notifications, setNotifications] = useState<AppNotification[]>(() =>
    readStorage<AppNotification[]>(NOTIFS_KEY, INITIAL_NOTIFICATIONS)
  );
  const [conversations, setConversations] = useState<ConversationThread[]>(() =>
    readStorage<ConversationThread[]>(CONVS_KEY, INITIAL_CONVERSATIONS)
  );
  const [staffContent, setStaffContent] = useState<StaffContentEntry[]>(() =>
    readStorage<StaffContentEntry[]>(STAFF_CONTENT_KEY, [])
  );
  const [verificationStatus, setVerificationStatus] = useState<VerificationStatus>(() =>
    readStorage<VerificationStatus>(VERIF_STATUS_KEY, VerificationStatus.notSubmitted)
  );
  const [verificationRequests, setVerificationRequests] = useState<StaffVerificationRequest[]>(() =>
    readStorage<StaffVerificationRequest[]>(VERIF_REQ_KEY, [])
  );
  const [transportRequests, setTransportRequests] = useState<StaffTransportRequest[]>(() =>
    readStorage<StaffTransportRequest[]>(TRANSPORT_REQ_KEY, [])
  );
  const [isDriverRegistered, setIsDriverRegistered] = useState<boolean>(() =>
    readStorage<boolean>(DRIVER_REG_KEY, false)
  );
  const [staffAccounts, setStaffAccounts] = useState<StaffAccount[]>(() =>
    readStorage<StaffAccount[]>(STAFF_ACCOUNTS_KEY, [])
  );
  const [auditLogs, setAuditLogs] = useState<AuditLogEntry[]>(() =>
    readStorage<AuditLogEntry[]>(AUDIT_LOGS_KEY, [])
  );
  // Active staff session lives strictly in memory (never written to localStorage)
  const [activeStaffSession, setActiveStaffSession] = useState<ActiveStaffSession | null>(null);

  useEffect(() => {
    const next = JSON.stringify(posts);
    if (window.localStorage.getItem(POSTS_KEY) !== next) writeStorage(POSTS_KEY, posts);
  }, [posts]);

  useEffect(() => {
    const next = JSON.stringify(notifications);
    if (window.localStorage.getItem(NOTIFS_KEY) !== next) writeStorage(NOTIFS_KEY, notifications);
  }, [notifications]);

  useEffect(() => {
    const next = JSON.stringify(conversations);
    if (window.localStorage.getItem(CONVS_KEY) !== next) writeStorage(CONVS_KEY, conversations);
  }, [conversations]);

  useEffect(() => {
    const next = JSON.stringify(staffContent);
    if (window.localStorage.getItem(STAFF_CONTENT_KEY) !== next) writeStorage(STAFF_CONTENT_KEY, staffContent);
  }, [staffContent]);

  useEffect(() => {
    const next = JSON.stringify(verificationStatus);
    if (window.localStorage.getItem(VERIF_STATUS_KEY) !== next) writeStorage(VERIF_STATUS_KEY, verificationStatus);
  }, [verificationStatus]);

  useEffect(() => {
    const ok = writeStorage(VERIF_REQ_KEY, verificationRequests);
    if (!ok) {
      writeStorage(
        VERIF_REQ_KEY,
        verificationRequests.map((r) => ({
          ...r,
          selfieDataUrl: undefined,
          idFrontDataUrl: undefined,
          idBackDataUrl: undefined,
        }))
      );
    }
  }, [verificationRequests]);

  useEffect(() => {
    const ok = writeStorage(TRANSPORT_REQ_KEY, transportRequests);
    if (!ok) {
      writeStorage(
        TRANSPORT_REQ_KEY,
        transportRequests.map((r) => ({
          ...r,
          plateImageDataUrl: undefined,
          vehicleImageDataUrl: undefined,
        }))
      );
    }
  }, [transportRequests]);

  useEffect(() => {
    const next = JSON.stringify(isDriverRegistered);
    if (window.localStorage.getItem(DRIVER_REG_KEY) !== next) writeStorage(DRIVER_REG_KEY, isDriverRegistered);
  }, [isDriverRegistered]);

  useEffect(() => {
    const next = JSON.stringify(staffAccounts);
    if (window.localStorage.getItem(STAFF_ACCOUNTS_KEY) !== next) writeStorage(STAFF_ACCOUNTS_KEY, staffAccounts);
  }, [staffAccounts]);

  useEffect(() => {
    const next = JSON.stringify(auditLogs);
    if (window.localStorage.getItem(AUDIT_LOGS_KEY) !== next) writeStorage(AUDIT_LOGS_KEY, auditLogs);
  }, [auditLogs]);

  // Live cross-tab sync so User App (/) and Staff Website (/staff) update instantly
  useEffect(() => {
    const onStorage = (ev: StorageEvent) => {
      if (!ev.newValue) return;
      try {
        if (ev.key === POSTS_KEY) setPosts(JSON.parse(ev.newValue) as CommunityPost[]);
        if (ev.key === NOTIFS_KEY) setNotifications(JSON.parse(ev.newValue) as AppNotification[]);
        if (ev.key === STAFF_CONTENT_KEY) setStaffContent(JSON.parse(ev.newValue) as StaffContentEntry[]);
        if (ev.key === VERIF_STATUS_KEY) setVerificationStatus(JSON.parse(ev.newValue) as VerificationStatus);
        if (ev.key === VERIF_REQ_KEY) setVerificationRequests(JSON.parse(ev.newValue) as StaffVerificationRequest[]);
        if (ev.key === TRANSPORT_REQ_KEY) setTransportRequests(JSON.parse(ev.newValue) as StaffTransportRequest[]);
        if (ev.key === DRIVER_REG_KEY) setIsDriverRegistered(JSON.parse(ev.newValue) as boolean);
        if (ev.key === STAFF_ACCOUNTS_KEY) setStaffAccounts(JSON.parse(ev.newValue) as StaffAccount[]);
        if (ev.key === AUDIT_LOGS_KEY) setAuditLogs(JSON.parse(ev.newValue) as AuditLogEntry[]);
      } catch {
        // ignore malformed storage event
      }
    };
    window.addEventListener('storage', onStorage);
    return () => window.removeEventListener('storage', onStorage);
  }, []);

  const hasCeoAccount = staffAccounts.some((acc) => acc.role === 'ceo');

  const logAudit = useCallback(
    (action: string, target: string, detail: string) => {
      const actor = activeStaffSession;
      const entry: AuditLogEntry = {
        id: `log-${Date.now()}-${Math.random().toString(36).slice(2, 6)}`,
        actorName: actor?.name || 'System',
        actorCode: actor?.staffCode || 'SYSTEM',
        actorRole: actor?.role || 'ceo',
        action,
        target,
        detail,
        timestamp: new Date().toISOString(),
      };
      setAuditLogs((prev) => [entry, ...prev].slice(0, 200));
    },
    [activeStaffSession]
  );

  const hasPermission = useCallback(
    (perm: StaffPermission): boolean => {
      if (!activeStaffSession) return false;
      if (activeStaffSession.role === 'ceo') return true;
      return activeStaffSession.permissions.includes(perm);
    },
    [activeStaffSession]
  );

  const claimCeoAccount = useCallback(
    async (input: { name: string; email: string; phone: string; password: string }) => {
      if (staffAccounts.some((a) => a.role === 'ceo')) {
        return { ok: false, error: 'A CEO account has already been configured.' };
      }
      if (!input.name.trim() || !input.email.includes('@')) {
        return { ok: false, error: 'Enter a valid full name and email address.' };
      }
      if (input.password.length < 8) {
        return { ok: false, error: 'CEO password must be at least 8 characters long.' };
      }

      const salt = generateSaltHex();
      const hash = await hashPassword(input.password, salt);
      const staffCode = generateStaffCode('ceo');
      const account: StaffAccount = {
        id: `staff-${Date.now()}`,
        staffCode,
        name: input.name.trim(),
        email: input.email.trim().toLowerCase(),
        phone: input.phone.trim(),
        department: 'Executive Leadership',
        role: 'ceo',
        permissions: [...CEO_ALL_PERMISSIONS],
        active: true,
        passwordSalt: salt,
        passwordHash: hash,
        mustChangePassword: false,
        createdAt: new Date().toISOString(),
        createdBy: 'First-run setup',
        lastLoginAt: new Date().toISOString(),
      };

      setStaffAccounts([account]);
      setActiveStaffSession({
        accountId: account.id,
        staffCode: account.staffCode,
        name: account.name,
        email: account.email,
        department: account.department,
        role: account.role,
        permissions: [...CEO_ALL_PERMISSIONS],
        mustChangePassword: false,
      });
      setAuditLogs((prev) => [
        {
          id: `log-${Date.now()}`,
          actorName: account.name,
          actorCode: account.staffCode,
          actorRole: 'ceo',
          action: 'CEO Account Created',
          target: account.staffCode,
          detail: 'Initialized executive CEO access for the Staff Operations Website.',
          timestamp: new Date().toISOString(),
        },
        ...prev,
      ]);

      return { ok: true, staffCode };
    },
    [staffAccounts]
  );

  const authenticateStaff = useCallback(
    async (identifier: string, password: string) => {
      const needle = identifier.trim().toLowerCase();
      if (!needle || !password) {
        return { ok: false, error: 'Enter your Staff ID (or email) and password.' };
      }
      const account = staffAccounts.find(
        (a) => a.staffCode.toLowerCase() === needle || a.email.toLowerCase() === needle
      );
      if (!account) {
        return { ok: false, error: 'Invalid Staff ID/email or password.' };
      }
      if (!account.active) {
        return { ok: false, error: 'This staff account is suspended. Contact the CEO.' };
      }
      const matched = await verifyPasswordHash(password, account.passwordSalt, account.passwordHash);
      if (!matched) {
        return { ok: false, error: 'Invalid Staff ID/email or password.' };
      }

      const nowIso = new Date().toISOString();
      setStaffAccounts((prev) =>
        prev.map((a) => (a.id === account.id ? { ...a, lastLoginAt: nowIso } : a))
      );

      const session: ActiveStaffSession = {
        accountId: account.id,
        staffCode: account.staffCode,
        name: account.name,
        email: account.email,
        department: account.department,
        role: account.role,
        permissions:
          account.role === 'ceo'
            ? [...CEO_ALL_PERMISSIONS]
            : (account.permissions as StaffPermission[]),
        mustChangePassword: account.mustChangePassword,
      };
      setActiveStaffSession(session);
      setAuditLogs((prev) => [
        {
          id: `log-${Date.now()}`,
          actorName: account.name,
          actorCode: account.staffCode,
          actorRole: account.role,
          action: 'Signed In',
          target: account.staffCode,
          detail: `${account.role.toUpperCase()} portal session started.`,
          timestamp: nowIso,
        },
        ...prev,
      ]);

      return { ok: true };
    },
    [staffAccounts]
  );

  const signOutStaff = useCallback(() => {
    if (activeStaffSession && !activeStaffSession.isPreview) {
      logAudit('Signed Out', activeStaffSession.staffCode, 'Staff portal session ended.');
    }
    setActiveStaffSession(null);
  }, [activeStaffSession, logAudit]);

  // Temporary development-only inspection session (in-memory only; remove before launch)
  const enterPreviewSession = useCallback(() => {
    setActiveStaffSession({
      accountId: 'preview-inspection',
      staffCode: 'PREVIEW-DEV',
      name: 'Preview Inspector',
      email: 'preview@gharvest.local',
      department: 'Development Preview',
      role: 'ceo',
      permissions: [...CEO_ALL_PERMISSIONS],
      mustChangePassword: false,
      isPreview: true,
    });
  }, []);

  const createWorkerAccount = useCallback(
    async (input: {
      name: string;
      email: string;
      phone: string;
      department: string;
      role: StaffRole;
      permissions?: StaffPermission[];
      customPassword?: string;
    }): Promise<CreatedStaffCredentials | { error: string }> => {
      if (activeStaffSession?.role !== 'ceo') {
        return { error: 'Only the CEO can create staff accounts and generate passwords.' };
      }
      if (!input.name.trim() || !input.email.includes('@')) {
        return { error: 'Enter a valid employee full name and email address.' };
      }
      const lowerEmail = input.email.trim().toLowerCase();
      if (staffAccounts.some((a) => a.email.toLowerCase() === lowerEmail)) {
        return { error: 'An account with this email already exists.' };
      }

      const oneTimePassword =
        input.customPassword && input.customPassword.trim().length >= 8
          ? input.customPassword.trim()
          : generateStrongPassword();
      const salt = generateSaltHex();
      const hash = await hashPassword(oneTimePassword, salt);
      const staffCode = generateStaffCode(input.role);

      const permissions =
        input.role === 'ceo'
          ? [...CEO_ALL_PERMISSIONS]
          : input.permissions && input.permissions.length > 0
            ? input.permissions
            : [...WORKER_DEFAULT_PERMISSIONS];

      const account: StaffAccount = {
        id: `staff-${Date.now()}`,
        staffCode,
        name: input.name.trim(),
        email: lowerEmail,
        phone: input.phone.trim(),
        department: input.department.trim() || 'Operations',
        role: input.role,
        permissions,
        active: true,
        passwordSalt: salt,
        passwordHash: hash,
        mustChangePassword: true,
        createdAt: new Date().toISOString(),
        createdBy: `${activeStaffSession.name} (${activeStaffSession.staffCode})`,
      };

      setStaffAccounts((prev) => [account, ...prev]);
      logAudit(
        'Created Staff Account',
        staffCode,
        `Added ${account.name} as ${account.role.toUpperCase()} (${permissions.length} permissions) and generated a one-time password.`
      );

      return { account, oneTimePassword };
    },
    [activeStaffSession, logAudit, staffAccounts]
  );

  const resetStaffPassword = useCallback(
    async (accountId: string) => {
      if (activeStaffSession?.role !== 'ceo') {
        return { ok: false, error: 'Only the CEO can reset employee passwords.' };
      }
      const target = staffAccounts.find((a) => a.id === accountId);
      if (!target) return { ok: false, error: 'Staff account not found.' };

      const oneTimePassword = generateStrongPassword();
      const salt = generateSaltHex();
      const hash = await hashPassword(oneTimePassword, salt);

      setStaffAccounts((prev) =>
        prev.map((a) =>
          a.id === accountId
            ? {
                ...a,
                passwordSalt: salt,
                passwordHash: hash,
                mustChangePassword: a.role !== 'ceo',
              }
            : a
        )
      );
      logAudit(
        'Reset Password',
        target.staffCode,
        `Generated a new one-time password for ${target.name}.`
      );
      return { ok: true, oneTimePassword, staffCode: target.staffCode };
    },
    [activeStaffSession, logAudit, staffAccounts]
  );

  const updateStaffPermissions = useCallback(
    (accountId: string, permissions: StaffPermission[]) => {
      if (activeStaffSession?.role !== 'ceo') return;
      const target = staffAccounts.find((a) => a.id === accountId);
      if (!target || target.role === 'ceo') return;
      setStaffAccounts((prev) =>
        prev.map((a) => (a.id === accountId ? { ...a, permissions } : a))
      );
      logAudit(
        'Updated Permissions',
        target.staffCode,
        `Set ${permissions.length} allowed page(s) for ${target.name}.`
      );
    },
    [activeStaffSession, logAudit, staffAccounts]
  );

  const toggleStaffAccountActive = useCallback(
    (accountId: string) => {
      if (activeStaffSession?.role !== 'ceo') return;
      const target = staffAccounts.find((a) => a.id === accountId);
      if (!target || target.id === activeStaffSession.accountId) return;
      const nextActive = !target.active;
      setStaffAccounts((prev) =>
        prev.map((a) => (a.id === accountId ? { ...a, active: nextActive } : a))
      );
      logAudit(
        nextActive ? 'Reactivated Account' : 'Suspended Account',
        target.staffCode,
        `${target.name} was ${nextActive ? 'reactivated' : 'suspended'}.`
      );
    },
    [activeStaffSession, logAudit, staffAccounts]
  );

  const deleteStaffAccount = useCallback(
    (accountId: string) => {
      if (activeStaffSession?.role !== 'ceo') {
        return { ok: false, error: 'Only the CEO can remove staff accounts.' };
      }
      const target = staffAccounts.find((a) => a.id === accountId);
      if (!target) return { ok: false, error: 'Account not found.' };
      if (target.id === activeStaffSession.accountId) {
        return { ok: false, error: 'You cannot delete your own active CEO account.' };
      }
      setStaffAccounts((prev) => prev.filter((a) => a.id !== accountId));
      logAudit('Removed Staff Account', target.staffCode, `Removed ${target.name}.`);
      return { ok: true };
    },
    [activeStaffSession, logAudit, staffAccounts]
  );

  const changeOwnPassword = useCallback(
    async (currentPassword: string, newPassword: string) => {
      if (!activeStaffSession) return { ok: false, error: 'Not signed in.' };
      if (activeStaffSession.isPreview) {
        return { ok: false, error: 'Sign in with a real staff account to change passwords.' };
      }
      if (newPassword.length < 8) {
        return { ok: false, error: 'New password must be at least 8 characters long.' };
      }
      const account = staffAccounts.find((a) => a.id === activeStaffSession.accountId);
      if (!account) return { ok: false, error: 'Account not found.' };
      const ok = await verifyPasswordHash(currentPassword, account.passwordSalt, account.passwordHash);
      if (!ok) return { ok: false, error: 'Current password is incorrect.' };
      const salt = generateSaltHex();
      const hash = await hashPassword(newPassword, salt);
      setStaffAccounts((prev) =>
        prev.map((a) =>
          a.id === account.id
            ? { ...a, passwordSalt: salt, passwordHash: hash, mustChangePassword: false }
            : a
        )
      );
      setActiveStaffSession((s) => (s ? { ...s, mustChangePassword: false } : s));
      logAudit('Changed Own Password', account.staffCode, 'Password updated by account owner.');
      return { ok: true };
    },
    [activeStaffSession, logAudit, staffAccounts]
  );

  const addPost = useCallback(
    (author: string, role: string, body: string, imageUrl?: string, isStaffPost = false) => {
      const post: CommunityPost = {
        id: `post-${Date.now()}`,
        author,
        role,
        time: 'Just now',
        body,
        imageUrl,
        reactions: {},
        comments: [],
        isStaffPost,
      };
      setPosts((prev) => [post, ...prev]);
    },
    []
  );

  const deletePost = useCallback(
    (postId: string) => {
      setPosts((prev) => prev.filter((p) => p.id !== postId));
      if (activeStaffSession) {
        logAudit('Deleted Community Post', postId, 'Removed post from community feed.');
      }
    },
    [activeStaffSession, logAudit]
  );

  const toggleReaction = useCallback((postId: string, emoji: string) => {
    setPosts((prev) =>
      prev.map((post) => {
        if (post.id !== postId) return post;
        const reactions = { ...post.reactions };
        const previous = post.myReaction;
        if (previous) {
          reactions[previous] = Math.max(0, (reactions[previous] || 1) - 1);
          if (reactions[previous] === 0) delete reactions[previous];
        }
        if (previous === emoji) {
          return { ...post, reactions, myReaction: undefined };
        }
        reactions[emoji] = (reactions[emoji] || 0) + 1;
        return { ...post, reactions, myReaction: emoji };
      })
    );
  }, []);

  const addComment = useCallback(
    (postId: string, author: string, text: string, parentId?: string) => {
      const newComment: CommentItem = {
        id: `c-${Date.now()}`,
        postId,
        author,
        text,
        timestamp: 'Just now',
        replies: [],
      };
      const appendReply = (items: CommentItem[]): CommentItem[] =>
        items.map((item) => {
          if (item.id === parentId) {
            return { ...item, replies: [...item.replies, newComment] };
          }
          if (item.replies.length > 0) {
            return { ...item, replies: appendReply(item.replies) };
          }
          return item;
        });

      setPosts((prev) =>
        prev.map((post) => {
          if (post.id !== postId) return post;
          return {
            ...post,
            comments: parentId ? appendReply(post.comments) : [...post.comments, newComment],
          };
        })
      );
    },
    []
  );

  const addNotification = useCallback(
    (
      title: string,
      body: string,
      category: AppNotification['category'] = 'system',
      author?: string,
      targetUserEmail?: string
    ) => {
      const notif: AppNotification = {
        id: `n-${Date.now()}`,
        title,
        body,
        timestamp: 'Just now',
        read: false,
        category,
        author,
        targetUserEmail,
      };
      setNotifications((prev) => [notif, ...prev]);
    },
    []
  );

  const markAllNotificationsRead = useCallback(() => {
    setNotifications((prev) => prev.map((n) => ({ ...n, read: true })));
  }, []);

  const markNotificationRead = useCallback((id: string) => {
    setNotifications((prev) => prev.map((n) => (n.id === id ? { ...n, read: true } : n)));
  }, []);

  const sendMessage = useCallback((convId: string, text: string) => {
    const trimmed = text.trim();
    if (!trimmed) return;
    const msg = {
      id: `m-${Date.now()}`,
      sender: 'me' as const,
      text: trimmed,
      timestamp: new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' }),
    };
    setConversations((prev) =>
      prev.map((conv) =>
        conv.id === convId
          ? { ...conv, preview: trimmed, messages: [...conv.messages, msg] }
          : conv
      )
    );
  }, []);

  const addStaffContent = useCallback(
    (entry: Omit<StaffContentEntry, 'id' | 'createdAt'>) => {
      const created: StaffContentEntry = {
        ...entry,
        id: `${entry.type}-${Date.now()}`,
        createdAt: new Date().toISOString(),
      };
      setStaffContent((prev) => [created, ...prev]);
      if (entry.type === 'community') {
        addPost(entry.author, 'Official Staff Update', `${entry.title}\n\n${entry.description}`, entry.imageDataUrl, true);
      }
      if (entry.type === 'outbreak') {
        addNotification(`Outbreak Alert: ${entry.title}`, entry.description, 'staff', entry.author);
      }
    },
    [addNotification, addPost]
  );

  const deleteStaffContent = useCallback((id: string) => {
    setStaffContent((prev) => prev.filter((item) => item.id !== id));
  }, []);

  const submitVerification = useCallback(
    (req: Omit<StaffVerificationRequest, 'id' | 'submittedAt' | 'status'>) => {
      const created: StaffVerificationRequest = {
        ...req,
        id: `verif-${Date.now()}`,
        submittedAt: new Date().toISOString(),
        status: VerificationStatus.pending,
      };
      setVerificationRequests((prev) => [created, ...prev]);
      setVerificationStatus(VerificationStatus.pending);
      addNotification(
        'Verification submitted',
        `Your ${req.idCardType} submission is saved and waiting for staff review.`,
        'system',
        undefined,
        req.userEmail
      );
    },
    [addNotification]
  );

  const approveVerification = useCallback(
    (id: string, note?: string) => {
      const target = verificationRequests.find((r) => r.id === id);
      const reviewer = activeStaffSession?.name || 'Staff';
      setVerificationRequests((prev) =>
        prev.map((req) =>
          req.id === id
            ? {
                ...req,
                status: VerificationStatus.verified,
                reviewedBy: reviewer,
                reviewedAt: new Date().toISOString(),
                reviewNote: note,
              }
            : req
        )
      );
      setVerificationStatus(VerificationStatus.verified);
      addNotification(
        'Account verified',
        'Your GHarvest verification badge is now active.',
        'staff',
        reviewer,
        target?.userEmail
      );
      logAudit(
        'Approved User Verification',
        target?.userEmail || id,
        `Approved ${target?.idCardType || 'ID'} for ${target?.userName || 'user'}.`
      );
    },
    [activeStaffSession, addNotification, logAudit, verificationRequests]
  );

  const rejectVerification = useCallback(
    (id: string, note?: string) => {
      const target = verificationRequests.find((r) => r.id === id);
      const reviewer = activeStaffSession?.name || 'Staff';
      setVerificationRequests((prev) => prev.filter((req) => req.id !== id));
      setVerificationStatus(VerificationStatus.notSubmitted);
      addNotification(
        'Verification needs resubmission',
        note || 'Please upload clear photos of your valid Ghanaian ID and try again.',
        'staff',
        reviewer,
        target?.userEmail
      );
      logAudit(
        'Declined User Verification',
        target?.userEmail || id,
        note || `Declined ${target?.userName || 'user'} verification.`
      );
    },
    [activeStaffSession, addNotification, logAudit, verificationRequests]
  );

  const addTransportRequest = useCallback(
    (req: Omit<StaffTransportRequest, 'id' | 'submittedAt' | 'verified'>) => {
      const created: StaffTransportRequest = {
        ...req,
        id: `tr-req-${Date.now()}`,
        submittedAt: new Date().toISOString(),
        verified: false,
      };
      setTransportRequests((prev) => [created, ...prev]);
      setIsDriverRegistered(true);
      addNotification(
        'Transport registration received',
        `${req.vehicleName} (${req.plateNumber}) is queued for staff review.`,
        'transport'
      );
    },
    [addNotification]
  );

  const verifyTransportRequest = useCallback(
    (id: string) => {
      const target = transportRequests.find((r) => r.id === id);
      const reviewer = activeStaffSession?.name || 'Staff';
      setTransportRequests((prev) =>
        prev.map((r) =>
          r.id === id
            ? { ...r, verified: true, rejected: false, reviewedBy: reviewer, reviewedAt: new Date().toISOString() }
            : r
        )
      );
      addNotification(
        'Driver verified',
        `${target?.vehicleName || 'Your vehicle'} (${target?.plateNumber || ''}) has been verified by ${reviewer}.`,
        'transport',
        reviewer
      );
      logAudit(
        'Verified Driver',
        target?.plateNumber || id,
        `Verified ${target?.driverName || 'driver'} (${target?.vehicleName || ''}).`
      );
    },
    [activeStaffSession, addNotification, logAudit, transportRequests]
  );

  const rejectTransportRequest = useCallback(
    (id: string) => {
      const target = transportRequests.find((r) => r.id === id);
      const reviewer = activeStaffSession?.name || 'Staff';
      setTransportRequests((prev) =>
        prev.map((r) =>
          r.id === id
            ? { ...r, verified: false, rejected: true, reviewedBy: reviewer, reviewedAt: new Date().toISOString() }
            : r
        )
      );
      logAudit(
        'Declined Driver Application',
        target?.plateNumber || id,
        `Declined ${target?.driverName || 'driver'}.`
      );
    },
    [activeStaffSession, logAudit, transportRequests]
  );

  const trendingItems: TrendingItem[] = [
    ...staffContent
      .filter((e) => e.type === 'trending')
      .map((e) => ({
        id: e.id,
        name: e.title,
        price: e.price || 'Updated price',
        change: 'New',
        positive: true,
        imageUrl: e.imageDataUrl,
      })),
  ];

  const outbreaks: OutbreakItem[] = [
    ...staffContent
      .filter((e) => e.type === 'outbreak')
      .map((e) => ({
        id: e.id,
        title: e.title,
        imageUrl: e.imageDataUrl,
        region: e.region || 'Ghana',
        severity: e.severity || 'Medium',
        description: e.description,
        date: 'Staff alert',
      })),
  ];

  const sellerDrafts = staffContent.filter((e) => e.type === 'sellerDraft');
  const unreadNotifCount = notifications.filter((n) => !n.read).length;

  return (
    <StaffContext.Provider
      value={{
        posts,
        notifications,
        unreadNotifCount,
        conversations,
        staffContent,
        trendingItems,
        outbreaks,
        sellerDrafts,
        verificationStatus,
        verificationRequests,
        transportRequests,
        isDriverRegistered,
        staffAccounts,
        hasCeoAccount,
        activeStaffSession,
        auditLogs,
        hasPermission,
        claimCeoAccount,
        authenticateStaff,
        signOutStaff,
        enterPreviewSession,
        createWorkerAccount,
        resetStaffPassword,
        updateStaffPermissions,
        toggleStaffAccountActive,
        deleteStaffAccount,
        changeOwnPassword,
        logAudit,
        addPost,
        deletePost,
        toggleReaction,
        addComment,
        addNotification,
        markAllNotificationsRead,
        markNotificationRead,
        sendMessage,
        addStaffContent,
        deleteStaffContent,
        submitVerification,
        approveVerification,
        rejectVerification,
        addTransportRequest,
        verifyTransportRequest,
        rejectTransportRequest,
      }}
    >
      {children}
    </StaffContext.Provider>
  );
};

export function useStaff() {
  const ctx = useContext(StaffContext);
  if (!ctx) throw new Error('useStaff must be used within StaffProvider');
  return ctx;
}

export type StaffRole = 'ceo' | 'worker';

export type StaffPermission =
  | 'dashboard'
  | 'verify_users'
  | 'verify_drivers'
  | 'notifications'
  | 'buyer_assist'
  | 'seller_assist'
  | 'order_tracking'
  | 'market_moderation'
  | 'content_manager'
  | 'staff_management'
  | 'audit_logs'
  | 'settings';

export const WORKER_DEFAULT_PERMISSIONS: StaffPermission[] = [
  'verify_users',
  'verify_drivers',
  'notifications',
  'buyer_assist',
  'seller_assist',
  'order_tracking',
];

export const CEO_ALL_PERMISSIONS: StaffPermission[] = [
  'dashboard',
  'verify_users',
  'verify_drivers',
  'notifications',
  'buyer_assist',
  'seller_assist',
  'order_tracking',
  'market_moderation',
  'content_manager',
  'staff_management',
  'audit_logs',
  'settings',
];

export const PERMISSION_LABELS: Record<StaffPermission, { label: string; description: string }> = {
  dashboard: { label: 'Overview & Financials', description: 'KPI cards, revenue sparkline & summaries' },
  verify_users: { label: 'Verify Users', description: 'Review & approve/decline Ghanaian ID cards' },
  verify_drivers: { label: 'Verify Drivers', description: 'Review & approve/decline transport vehicles' },
  notifications: { label: 'Send Notifications', description: 'Broadcast or send targeted user alerts' },
  buyer_assist: { label: 'Assist Buyers', description: 'Find produce & place assisted orders' },
  seller_assist: { label: 'Assist Sellers', description: 'Save drafts or publish farm listings' },
  order_tracking: { label: 'Locate & Track Goods', description: 'Monitor orders, statuses & Ghana map' },
  market_moderation: { label: 'Market Moderation', description: 'Reclassify, verify, hide or restore items' },
  content_manager: { label: 'Home Content', description: 'Publish trending prices, outbreaks & lessons' },
  staff_management: { label: 'Staff & Passwords', description: 'Hire staff, generate passwords & set access' },
  audit_logs: { label: 'Audit Logs', description: 'Inspect timestamped staff activity history' },
  settings: { label: 'Portal Settings', description: 'Appearance & security preferences' },
};

function bytesToBase64(bytes: Uint8Array): string {
  let binary = '';
  for (let i = 0; i < bytes.length; i += 1) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary);
}

function base64ToBytes(b64: string): Uint8Array {
  const binary = atob(b64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

export function generateSaltHex(byteLength = 16): string {
  const bytes = new Uint8Array(byteLength);
  crypto.getRandomValues(bytes);
  return bytesToBase64(bytes);
}

export async function hashPassword(password: string, saltB64: string): Promise<string> {
  const encoder = new TextEncoder();
  const keyMaterial = await crypto.subtle.importKey(
    'raw',
    encoder.encode(password),
    'PBKDF2',
    false,
    ['deriveBits']
  );
  const saltBytes = base64ToBytes(saltB64);
  const saltBuffer = saltBytes.buffer.slice(
    saltBytes.byteOffset,
    saltBytes.byteOffset + saltBytes.byteLength
  ) as ArrayBuffer;
  const derivedBits = await crypto.subtle.deriveBits(
    {
      name: 'PBKDF2',
      salt: saltBuffer,
      iterations: 120000,
      hash: 'SHA-256',
    },
    keyMaterial,
    256
  );
  return bytesToBase64(new Uint8Array(derivedBits));
}

export async function verifyPasswordHash(
  password: string,
  saltB64: string,
  expectedHashB64: string
): Promise<boolean> {
  try {
    const computed = await hashPassword(password, saltB64);
    if (computed.length !== expectedHashB64.length) return false;
    let diff = 0;
    for (let i = 0; i < computed.length; i += 1) {
      diff |= computed.charCodeAt(i) ^ expectedHashB64.charCodeAt(i);
    }
    return diff === 0;
  } catch {
    return false;
  }
}

export function generateStrongPassword(): string {
  const upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
  const lower = 'abcdefghijkmnopqrstuvwxyz';
  const digits = '23456789';
  const symbols = '!@#$%^&*';
  const all = `${upper}${lower}${digits}${symbols}`;

  const randomChar = (alphabet: string) => {
    const buf = new Uint32Array(1);
    crypto.getRandomValues(buf);
    return alphabet[buf[0] % alphabet.length];
  };

  const chars: string[] = [
    randomChar(upper),
    randomChar(upper),
    randomChar(lower),
    randomChar(lower),
    randomChar(digits),
    randomChar(digits),
    randomChar(symbols),
  ];

  while (chars.length < 14) {
    chars.push(randomChar(all));
  }

  // Fisher-Yates shuffle using CSPRNG
  for (let i = chars.length - 1; i > 0; i -= 1) {
    const buf = new Uint32Array(1);
    crypto.getRandomValues(buf);
    const j = buf[0] % (i + 1);
    const tmp = chars[i];
    chars[i] = chars[j];
    chars[j] = tmp;
  }

  return chars.join('');
}

export function generateStaffCode(role: StaffRole): string {
  const buf = new Uint32Array(1);
  crypto.getRandomValues(buf);
  const num = 1000 + (buf[0] % 9000);
  return role === 'ceo' ? `GH-CEO-${num}` : `GH-WRK-${num}`;
}

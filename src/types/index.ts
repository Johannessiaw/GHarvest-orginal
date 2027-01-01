export enum AuthRole {
  user = 'user',
  staff = 'staff',
}

export enum OrderStatus {
  awaitingPayment = 'awaitingPayment',
  escrowHeld = 'escrowHeld',
  confirmed = 'confirmed',
  inTransit = 'inTransit',
  delivered = 'delivered',
  cancelled = 'cancelled',
}

export const ORDER_STATUS_LABELS: Record<OrderStatus, string> = {
  [OrderStatus.awaitingPayment]: 'Payment pending',
  [OrderStatus.escrowHeld]: 'Escrow held',
  [OrderStatus.confirmed]: 'Confirmed',
  [OrderStatus.inTransit]: 'In transit',
  [OrderStatus.delivered]: 'Delivered',
  [OrderStatus.cancelled]: 'Cancelled',
};

export enum VerificationStatus {
  notSubmitted = 'notSubmitted',
  pending = 'pending',
  verified = 'verified',
}

export type MarketStep =
  | 'home'
  | 'buyCategories'
  | 'list'
  | 'productDetail'
  | 'cart'
  | 'checkout'
  | 'orders'
  | 'sell';

export type MainTab = 'home' | 'profile' | 'market' | 'map' | 'activity';

export interface LatLng {
  lat: number;
  lng: number;
}

export interface UserProfile {
  name: string;
  email: string;
  phone?: string;
  location?: string;
  role: AuthRole;
  createdAt: string;
}

export interface MarketplaceItem {
  id: string;
  title: string;
  category: string;
  imageUrl?: string;
  imageDataUrl?: string;
  isVerified?: boolean;
  isDemoListing?: boolean;
  priceGhc: number;
  unit: string;
  location: string;
  latitude?: number;
  longitude?: number;
  sellerName: string;
  farmerPhone: string;
  distanceKm: number;
  stockAvailable: number;
  deliveryEta: string;
  description: string;
  rating: number;
  tags: string[];
  isAvailable: boolean;
  isUserListing?: boolean;
}

export interface CartItem {
  item: MarketplaceItem;
  quantity: number;
}

export interface Order {
  id: string;
  items: CartItem[];
  subtotal: number;
  escrowFee: number;
  total: number;
  paymentMethod: string;
  status: OrderStatus;
  createdAt: string;
  buyerName?: string;
  buyerEmail?: string;
  buyerPhone?: string;
  deliveryLocation?: string;
  assistedBy?: string;
  trackingNote?: string;
  updatedAt?: string;
}

export interface MarketCategoryInfo {
  id: string;
  label: string;
  icon: string;
  subtitle: string;
}

export interface MarketServiceInfo {
  id: string;
  label: string;
  icon: string;
  subtitle: string;
}

export interface FoodCategoryExample {
  name: string;
  description: string;
}

export interface CommentItem {
  id: string;
  postId: string;
  author: string;
  text: string;
  timestamp: string;
  replies: CommentItem[];
}

export interface CommunityPost {
  id: string;
  author: string;
  role: string;
  time: string;
  body: string;
  imageUrl?: string;
  reactions: Record<string, number>;
  myReaction?: string;
  comments: CommentItem[];
  isStaffPost?: boolean;
}

export interface UserStatusUpdate {
  id: string;
  authorId: string;
  author: string;
  body: string;
  imageUrl?: string;
  createdAt: string;
  expiresAt: string;
}

export interface TrendingItem {
  id: string;
  name: string;
  price: string;
  change: string;
  positive: boolean;
  imageUrl?: string;
}

export interface OutbreakItem {
  id: string;
  title: string;
  imageUrl?: string;
  region: string;
  severity: 'High' | 'Medium' | 'Low';
  description: string;
  date: string;
}

export interface GhanaIdCard {
  id: string;
  name: string;
  description: string;
  icon: string;
}

export interface GhanaTransportType {
  id: string;
  name: string;
  description: string;
  baseFareGhc: number;
  farePerKmGhc: number;
  avgSpeedKmh: number;
  seats: number;
  capacity: string;
}

export interface RiderProfile {
  id: string;
  name: string;
  phone: string;
  transportTypeId: string;
  vehicleName: string;
  plateNumber: string;
  rating: number;
  trips: number;
  status: 'available' | 'busy' | 'offline';
  location: LatLng;
  isVerified: boolean;
}

export interface GhanaDestination {
  name: string;
  location: LatLng;
  region: string;
}

export interface TransportOption {
  title: string;
  transportType: string;
  distance: string;
  eta: string;
}

export interface ActivityItem {
  id: string;
  title: string;
  subtitle: string;
  timestamp: string;
}

export interface AppNotification {
  id: string;
  title: string;
  body: string;
  timestamp: string;
  read: boolean;
  author?: string;
  category?: 'system' | 'market' | 'staff' | 'transport';
  targetUserEmail?: string;
}

export interface ChatMessage {
  id: string;
  sender: 'me' | 'them';
  text: string;
  timestamp: string;
}

export interface ConversationThread {
  id: string;
  name: string;
  role: string;
  preview: string;
  messages: ChatMessage[];
}

export interface StaffContentEntry {
  id: string;
  type: 'trending' | 'outbreak' | 'community' | 'sellerDraft';
  title: string;
  description: string;
  author: string;
  createdAt: string;
  imageDataUrl?: string;
  region?: string;
  price?: string;
  severity?: 'High' | 'Medium' | 'Low';
}

export interface StaffVerificationRequest {
  id: string;
  userName: string;
  userEmail: string;
  idCardType: string;
  submittedAt: string;
  status: VerificationStatus;
  selfieDataUrl?: string;
  idFrontDataUrl?: string;
  idBackDataUrl?: string;
  reviewedBy?: string;
  reviewedAt?: string;
  reviewNote?: string;
}

export interface StaffTransportRequest {
  id: string;
  driverName: string;
  phone: string;
  vehicleType: string;
  vehicleName: string;
  plateNumber: string;
  submittedAt: string;
  verified: boolean;
  rejected?: boolean;
  plateImageDataUrl?: string;
  vehicleImageDataUrl?: string;
  reviewedBy?: string;
  reviewedAt?: string;
}

export interface StaffAccount {
  id: string;
  staffCode: string;
  name: string;
  email: string;
  phone: string;
  department: string;
  role: 'ceo' | 'worker';
  permissions: string[];
  active: boolean;
  passwordSalt: string;
  passwordHash: string;
  mustChangePassword: boolean;
  createdAt: string;
  createdBy: string;
  lastLoginAt?: string;
}

export interface AuditLogEntry {
  id: string;
  actorName: string;
  actorCode: string;
  actorRole: 'ceo' | 'worker';
  action: string;
  target: string;
  detail: string;
  timestamp: string;
}

import type { LatLng } from '../types';

export const GHANA_CENTER: LatLng = { lat: 7.9465, lng: -1.0232 };
export const ACCRA_FALLBACK: LatLng = { lat: 5.6037, lng: -0.187 };
export const TECHIMAN_CENTER: LatLng = { lat: 7.5844, lng: -1.9393 };

export function haversineDistanceKm(a: LatLng, b: LatLng): number {
  const R = 6371;
  const dLat = ((b.lat - a.lat) * Math.PI) / 180;
  const dLng = ((b.lng - a.lng) * Math.PI) / 180;
  const sinLat = Math.sin(dLat / 2);
  const sinLng = Math.sin(dLng / 2);
  const c =
    sinLat * sinLat +
    Math.cos((a.lat * Math.PI) / 180) * Math.cos((b.lat * Math.PI) / 180) * sinLng * sinLng;
  return R * 2 * Math.atan2(Math.sqrt(c), Math.sqrt(1 - c));
}

export function getLocationCoords(locationName: string): LatLng {
  const lower = locationName.toLowerCase();
  if (lower.includes('techiman') || lower.includes('bono east')) return { lat: 7.5844, lng: -1.9393 };
  if (lower.includes('kumasi') || lower.includes('ashanti')) return { lat: 6.6885, lng: -1.6244 };
  if (lower.includes('tamale') || lower.includes('northern')) return { lat: 9.4034, lng: -0.8424 };
  if (lower.includes('bolgatanga')) return { lat: 10.7856, lng: -0.8514 };
  if (lower.includes('takoradi') || lower.includes('western')) return { lat: 4.8927, lng: -1.7543 };
  if (lower.includes('cape coast') || lower.includes('central')) return { lat: 5.1035, lng: -1.2466 };
  if (lower.includes('tema')) return { lat: 5.6698, lng: -0.0166 };
  if (lower.includes('eastern') || lower.includes('koforidua')) return { lat: 6.0941, lng: -0.2591 };
  if (lower.includes('sunyani')) return { lat: 7.3349, lng: -2.3123 };
  return ACCRA_FALLBACK;
}

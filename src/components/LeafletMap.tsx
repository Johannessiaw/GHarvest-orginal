import React, { useEffect, useRef } from 'react';
import L from 'leaflet';
import type { LatLng } from '../types';

export interface MapMarkerSpec {
  id: string;
  position: LatLng;
  label?: string;
  color?: string;
  popupHtml?: string;
  onClick?: () => void;
}

interface LeafletMapProps {
  center: LatLng;
  zoom?: number;
  markers?: MapMarkerSpec[];
  polyline?: LatLng[];
  polylineColor?: string;
  onMapClick?: (pos: LatLng) => void;
  darkTiles?: boolean;
  className?: string;
}

function createPinIcon(color: string, label?: string) {
  const badge = label
    ? `<span style="position:absolute;top:-22px;left:50%;transform:translateX(-50%);background:#10221B;color:#fff;font-size:10px;font-weight:700;padding:1px 6px;border-radius:9999px;white-space:nowrap;box-shadow:0 2px 6px rgba(0,0,0,.3);">${label}</span>`
    : '';
  return L.divIcon({
    className: 'gh-custom-pin',
    html: `<div style="position:relative;width:24px;height:24px;">
      ${badge}
      <div style="width:20px;height:20px;border-radius:9999px;background:${color};border:3px solid #fff;box-shadow:0 2px 8px rgba(0,0,0,.35);margin:2px auto;"></div>
    </div>`,
    iconSize: [24, 24],
    iconAnchor: [12, 12],
  });
}

export const LeafletMap: React.FC<LeafletMapProps> = ({
  center,
  zoom = 7,
  markers = [],
  polyline,
  polylineColor = '#194D3D',
  onMapClick,
  darkTiles = false,
  className = 'h-72 w-full',
}) => {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const mapRef = useRef<L.Map | null>(null);
  const tileRef = useRef<L.TileLayer | null>(null);
  const layerGroupRef = useRef<L.LayerGroup | null>(null);
  const clickHandlerRef = useRef(onMapClick);

  clickHandlerRef.current = onMapClick;

  useEffect(() => {
    if (!containerRef.current || mapRef.current) return;

    const map = L.map(containerRef.current, {
      center: [center.lat, center.lng],
      zoom,
      zoomControl: true,
    });

    const tileUrl = darkTiles
      ? 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png'
      : 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png';

    tileRef.current = L.tileLayer(tileUrl, {
      maxZoom: 19,
      attribution: '&copy; OpenStreetMap contributors',
    }).addTo(map);

    layerGroupRef.current = L.layerGroup().addTo(map);

    map.on('click', (e: L.LeafletMouseEvent) => {
      if (clickHandlerRef.current) {
        clickHandlerRef.current({ lat: e.latlng.lat, lng: e.latlng.lng });
      }
    });

    mapRef.current = map;

    const timer = window.setTimeout(() => {
      map.invalidateSize();
    }, 150);
    const resizeObserver = new ResizeObserver(() => map.invalidateSize({ pan: false }));
    resizeObserver.observe(containerRef.current);

    return () => {
      window.clearTimeout(timer);
      resizeObserver.disconnect();
      map.remove();
      mapRef.current = null;
      layerGroupRef.current = null;
      tileRef.current = null;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  useEffect(() => {
    const map = mapRef.current;
    if (!map) return;
    const tileUrl = darkTiles
      ? 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png'
      : 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png';
    if (tileRef.current) {
      map.removeLayer(tileRef.current);
    }
    tileRef.current = L.tileLayer(tileUrl, {
      maxZoom: 19,
      attribution: '&copy; OpenStreetMap contributors',
    }).addTo(map);
  }, [darkTiles]);

  useEffect(() => {
    const map = mapRef.current;
    if (!map) return;
    map.setView([center.lat, center.lng], zoom, { animate: true });
  }, [center.lat, center.lng, zoom]);

  useEffect(() => {
    const group = layerGroupRef.current;
    if (!group) return;
    group.clearLayers();

    if (polyline && polyline.length >= 2) {
      L.polyline(
        polyline.map((p) => [p.lat, p.lng] as [number, number]),
        { color: polylineColor, weight: 4, opacity: 0.9, dashArray: '8 6' }
      ).addTo(group);
    }

    markers.forEach((m) => {
      const marker = L.marker([m.position.lat, m.position.lng], {
        icon: createPinIcon(m.color || '#194D3D', m.label),
      });
      if (m.popupHtml) {
        marker.bindPopup(m.popupHtml);
      }
      if (m.onClick) {
        marker.on('click', () => m.onClick?.());
      }
      marker.addTo(group);
    });
  }, [markers, polyline, polylineColor]);

  return (
    <div
      ref={containerRef}
      className={`overflow-hidden rounded-2xl bg-[#E3EBE4] dark:bg-[#11161D] ${className}`}
    />
  );
};

import React, { useEffect, useState } from 'react';
import {
  ArrowLeft,
  Camera,
  CheckCircle2,
  Compass,
  Crosshair,
  MapPin,
  Navigation,
  Star,
  Truck,
  UserPlus,
  Users,
} from 'lucide-react';
import {
  GHANA_DESTINATIONS,
  GHANA_TRANSPORT_TYPES,
  SAMPLE_RIDERS,
} from '../../data/catalog';
import type { GhanaTransportType, LatLng } from '../../types';
import { ACCRA_FALLBACK, GHANA_CENTER, haversineDistanceKm } from '../../lib/geo';
import { fileToDataUrl, formatCurrencyGhc } from '../../lib/storage';
import { useStaff } from '../../context/StaffContext';
import { useAuth } from '../../context/AuthContext';
import { useToast } from '../../context/ToastContext';
import { LeafletMap, type MapMarkerSpec } from '../../components/LeafletMap';

type TransportView = 'landing' | 'types' | 'map' | 'drive' | 'register';

interface MapExplorerScreenProps {
  prefillDestination?: {
    coords: LatLng;
    label: string;
    transportType?: GhanaTransportType;
  } | null;
  onClearPrefill?: () => void;
}

export const MapExplorerScreen: React.FC<MapExplorerScreenProps> = ({
  prefillDestination,
  onClearPrefill,
}) => {
  const { currentUser } = useAuth();
  const { isDriverRegistered, addTransportRequest } = useStaff();
  const { showToast } = useToast();

  const [view, setView] = useState<TransportView>('landing');
  const [selectedType, setSelectedType] = useState<GhanaTransportType>(GHANA_TRANSPORT_TYPES[0]);

  // Interactive routing map state
  const [fromPin, setFromPin] = useState<LatLng>(ACCRA_FALLBACK);
  const [toPin, setToPin] = useState<LatLng | null>(null);
  const [tapMode, setTapMode] = useState<'from' | 'to'>('to');
  const [gpsNotice, setGpsNotice] = useState('Defaulting to Accra (tap GPS to locate)');
  const [bookingNotice, setBookingNotice] = useState(false);

  // Driver online state
  const [driverOnline, setDriverOnline] = useState(false);

  // Register transport form
  const [regType, setRegType] = useState(GHANA_TRANSPORT_TYPES[0].name);
  const [regDriverName, setRegDriverName] = useState(currentUser?.name || '');
  const [regPhone, setRegPhone] = useState(currentUser?.phone || '+233 ');
  const [regVehicleName, setRegVehicleName] = useState('');
  const [regPlate, setRegPlate] = useState('');
  const [platePhoto, setPlatePhoto] = useState<string | undefined>(undefined);
  const [vehiclePhoto, setVehiclePhoto] = useState<string | undefined>(undefined);

  useEffect(() => {
    if (prefillDestination) {
      setToPin(prefillDestination.coords);
      if (prefillDestination.transportType) {
        setSelectedType(prefillDestination.transportType);
        setView('map');
      } else {
        setView('types');
      }
    }
  }, [prefillDestination]);

  const handleUseGps = () => {
    if (!navigator.geolocation) {
      setFromPin(ACCRA_FALLBACK);
      setGpsNotice('GPS unavailable — using Accra fallback.');
      return;
    }
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        setFromPin({ lat: pos.coords.latitude, lng: pos.coords.longitude });
        setGpsNotice('Using your current GPS location.');
        showToast('Pickup pin set to current location.', 'success');
      },
      () => {
        setFromPin(ACCRA_FALLBACK);
        setGpsNotice('Location permission denied — using Accra fallback.');
        showToast('Using Accra as default pickup location.', 'warning');
      }
    );
  };

  const handlePickPhoto = async (
    e: React.ChangeEvent<HTMLInputElement>,
    setter: (v: string) => void
  ) => {
    const file = e.target.files?.[0];
    if (!file) return;
    try {
      setter(await fileToDataUrl(file, 720, 0.72));
    } catch {
      showToast('Could not read photo.', 'warning');
    }
  };

  const handleRegisterSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (!regDriverName.trim() || !regVehicleName.trim() || !regPlate.trim()) {
      showToast('Complete driver name, vehicle name, and plate number.', 'warning');
      return;
    }
    addTransportRequest({
      driverName: regDriverName.trim(),
      phone: regPhone.trim(),
      vehicleType: regType,
      vehicleName: regVehicleName.trim(),
      plateNumber: regPlate.trim().toUpperCase(),
      plateImageDataUrl: platePhoto,
      vehicleImageDataUrl: vehiclePhoto,
    });
    showToast('Transport registration submitted for local staff review.', 'success');
    setView('landing');
  };

  const distanceKm = toPin ? haversineDistanceKm(fromPin, toPin) : 0;
  const estFare = toPin
    ? selectedType.baseFareGhc + distanceKm * selectedType.farePerKmGhc
    : selectedType.baseFareGhc;
  const estMinutes = toPin
    ? Math.max(5, Math.round((distanceKm / selectedType.avgSpeedKmh) * 60))
    : 0;

  if (view === 'landing') {
    return (
      <div className="relative min-h-screen overflow-hidden pb-24">
        <img
          src="/assets/images/map.jpg"
          alt="Ghana map"
          className="absolute inset-0 h-full w-full object-cover"
        />
        <div className="absolute inset-0 bg-gradient-to-b from-[#0E3A2C]/65 via-[#0E3A2C]/55 to-[#091F18]/92" />

        <div className="relative z-10 flex min-h-screen flex-col justify-between px-5 pb-28 pt-10 text-white">
          <div>
            <p className="text-xs font-bold uppercase tracking-widest text-[#E2BE67]">
              GHarvest Logistics
            </p>
            <h1 className="mt-1 text-3xl font-extrabold leading-tight">
              Move with GHarvest
            </h1>
            <p className="mt-2 max-w-xs text-sm text-white/85">
              Connect harvests from farm gate to market with Aboboya, Okada, pickups, and cargo trucks across Ghana.
            </p>
          </div>

          <div className="space-y-3">
            <button
              type="button"
              onClick={() => setView('types')}
              className="flex w-full items-center gap-4 rounded-3xl bg-white p-4 text-left text-[#10221B] shadow-xl transition hover:bg-[#F5F7F5]"
            >
              <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl bg-[#194D3D] text-white">
                <Truck className="h-6 w-6" />
              </div>
              <div>
                <p className="text-base font-extrabold">Seek means of transport</p>
                <p className="text-xs text-[#52665A]">Compare 9 Ghana vehicle types & estimate fare</p>
              </div>
            </button>

            <button
              type="button"
              onClick={() => setView('drive')}
              className="flex w-full items-center gap-4 rounded-3xl bg-[#CDA54D] p-4 text-left text-[#10221B] shadow-xl transition hover:bg-[#d9b462]"
            >
              <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl bg-[#10221B] text-[#E2BE67]">
                <Navigation className="h-6 w-6" />
              </div>
              <div>
                <p className="text-base font-extrabold">Let&apos;s Drive</p>
                <p className="text-xs text-[#10221B]/80">Go online and track pickup assignments</p>
              </div>
            </button>

            <button
              type="button"
              onClick={() => setView('register')}
              className="flex w-full items-center gap-4 rounded-3xl border border-white/25 bg-white/12 p-4 text-left text-white backdrop-blur-md transition hover:bg-white/20"
            >
              <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl bg-white/20">
                <UserPlus className="h-6 w-6" />
              </div>
              <div>
                <p className="text-base font-extrabold">Register means of transport</p>
                <p className="text-xs text-white/80">Submit vehicle & plate details for verification</p>
              </div>
            </button>
          </div>
        </div>
      </div>
    );
  }

  return (
    <div className="min-h-screen px-4 pb-28 pt-4">
      <div className="mb-4 flex items-center gap-3">
        <button
          type="button"
          onClick={() => {
            if (view === 'map') {
              setView('types');
            } else {
              onClearPrefill?.();
              setView('landing');
            }
          }}
          className="flex h-10 w-10 items-center justify-center rounded-xl border border-[#DAE2DB] bg-white dark:border-[#303734] dark:bg-[#171B19]"
        >
          <ArrowLeft className="h-5 w-5" />
        </button>
        <div>
          <h1 className="text-lg font-extrabold">
            {view === 'types' && 'Choose transport type'}
            {view === 'map' && selectedType.name}
            {view === 'drive' && "Let's Drive"}
            {view === 'register' && 'Register vehicle'}
          </h1>
          {prefillDestination && view === 'types' && (
            <p className="text-xs text-[#194D3D] dark:text-[#3AA775]">
              Destination prefilled: {prefillDestination.label}
            </p>
          )}
        </div>
      </div>

      {/* TRANSPORT TYPE PICKER */}
      {view === 'types' && (
        <div className="space-y-3">
          {GHANA_TRANSPORT_TYPES.map((type) => (
            <button
              type="button"
              key={type.id}
              onClick={() => {
                setSelectedType(type);
                setView('map');
              }}
              className="flex w-full items-center gap-3.5 rounded-2xl border border-[#DAE2DB] bg-white p-4 text-left shadow-sm transition hover:border-[#194D3D] dark:border-[#303734] dark:bg-[#171B19]"
            >
              <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl bg-[#194D3D]/10 text-[#194D3D] dark:bg-[#3AA775]/15 dark:text-[#3AA775]">
                <Truck className="h-6 w-6" />
              </div>
              <div className="flex-1">
                <div className="flex items-center justify-between gap-2">
                  <p className="text-sm font-extrabold">{type.name}</p>
                  <span className="text-xs font-bold text-[#194D3D] dark:text-[#3AA775]">
                    {formatCurrencyGhc(type.baseFareGhc)}+
                  </span>
                </div>
                <p className="mt-0.5 text-xs text-[#52665A] dark:text-[#AEB7B2]">
                  {type.description}
                </p>
                <div className="mt-1.5 flex items-center gap-3 text-[11px] font-semibold text-[#52665A] dark:text-[#AEB7B2]">
                  <span className="inline-flex items-center gap-1">
                    <Users className="h-3 w-3" /> {type.seats} seat(s)
                  </span>
                  <span>{type.capacity}</span>
                  <span>{formatCurrencyGhc(type.farePerKmGhc)}/km</span>
                </div>
              </div>
            </button>
          ))}
        </div>
      )}

      {/* INTERACTIVE TRANSPORT MAP */}
      {view === 'map' && (
        <div className="space-y-4">
          <div className="flex flex-wrap items-center gap-2">
            <button
              type="button"
              onClick={() => setTapMode('from')}
              className={`rounded-xl px-3 py-2 text-xs font-bold ${
                tapMode === 'from'
                  ? 'bg-[#194D3D] text-white dark:bg-[#3AA775] dark:text-[#090B0A]'
                  : 'border border-[#DAE2DB] bg-white dark:border-[#303734] dark:bg-[#171B19]'
              }`}
            >
              Tap sets FROM
            </button>
            <button
              type="button"
              onClick={() => setTapMode('to')}
              className={`rounded-xl px-3 py-2 text-xs font-bold ${
                tapMode === 'to'
                  ? 'bg-[#CDA54D] text-[#10221B]'
                  : 'border border-[#DAE2DB] bg-white dark:border-[#303734] dark:bg-[#171B19]'
              }`}
            >
              Tap sets TO
            </button>
            <button
              type="button"
              onClick={handleUseGps}
              className="ml-auto inline-flex items-center gap-1.5 rounded-xl border border-[#DAE2DB] bg-white px-3 py-2 text-xs font-bold dark:border-[#303734] dark:bg-[#171B19]"
            >
              <Crosshair className="h-3.5 w-3.5 text-[#194D3D] dark:text-[#3AA775]" />
              GPS
            </button>
          </div>

          <p className="text-[11px] font-medium text-[#52665A] dark:text-[#AEB7B2]">{gpsNotice}</p>

          {(() => {
            const markers: MapMarkerSpec[] = [
              { id: 'from', position: fromPin, label: 'FROM', color: '#194D3D' },
              ...(toPin ? [{ id: 'to', position: toPin, label: 'TO', color: '#CDA54D' }] : []),
              ...SAMPLE_RIDERS.filter((r) => r.transportTypeId === selectedType.id).map((r) => ({
                id: r.id,
                position: r.location,
                color: '#2A6A4F',
                popupHtml: `<strong>${r.name} (sample)</strong><br/>${r.vehicleName} • ${r.plateNumber}`,
              })),
            ];
            return (
              <LeafletMap
                center={toPin || fromPin}
                zoom={toPin ? 7 : 12}
                markers={markers}
                polyline={toPin ? [fromPin, toPin] : undefined}
                onMapClick={(pos) => {
                  if (tapMode === 'from') setFromPin(pos);
                  else setToPin(pos);
                }}
                className="h-72 w-full border border-[#DAE2DB] dark:border-[#303734] md:h-[min(60vh,36rem)]"
              />
            );
          })()}

          <div>
            <p className="mb-2 text-xs font-bold text-[#52665A] dark:text-[#AEB7B2]">
              Quick Ghana market destinations
            </p>
            <div className="no-scrollbar flex gap-2 overflow-x-auto pb-1">
              {GHANA_DESTINATIONS.map((dest) => (
                <button
                  type="button"
                  key={dest.name}
                  onClick={() => setToPin(dest.location)}
                  className="shrink-0 rounded-xl border border-[#DAE2DB] bg-white px-3 py-1.5 text-xs font-semibold hover:border-[#194D3D] dark:border-[#303734] dark:bg-[#171B19]"
                >
                  {dest.name}
                </button>
              ))}
            </div>
          </div>

          <div className="rounded-3xl border border-[#DAE2DB] bg-white p-4 shadow-sm dark:border-[#303734] dark:bg-[#171B19]">
            <div className="flex items-center justify-between">
              <div>
                <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">Estimated fare</p>
                <p className="text-2xl font-extrabold text-[#194D3D] dark:text-[#3AA775]">
                  {formatCurrencyGhc(estFare)}
                </p>
              </div>
              <div className="text-right text-xs text-[#52665A] dark:text-[#AEB7B2]">
                <p>{toPin ? `${distanceKm.toFixed(1)} km straight-line` : 'Tap destination'}</p>
                {toPin && <p className="font-semibold">~{estMinutes} mins</p>}
              </div>
            </div>
            <p className="mt-2 text-[11px] text-[#52665A] dark:text-[#AEB7B2]">
              Sample riders shown are offline test records, not live driver availability.
            </p>
            <button
              type="button"
              onClick={() => setBookingNotice(true)}
              className="mt-3 w-full rounded-2xl bg-[#194D3D] py-3.5 text-sm font-extrabold text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
            >
              Request {selectedType.name}
            </button>
          </div>

          {SAMPLE_RIDERS.filter((r) => r.transportTypeId === selectedType.id).length > 0 && (
            <div className="space-y-2">
              <h3 className="text-xs font-extrabold uppercase tracking-wide text-[#52665A] dark:text-[#AEB7B2]">
                Sample nearby riders
              </h3>
              {SAMPLE_RIDERS.filter((r) => r.transportTypeId === selectedType.id).map((rider) => (
                <div
                  key={rider.id}
                  className="flex items-center justify-between rounded-2xl border border-[#DAE2DB] bg-white p-3 dark:border-[#303734] dark:bg-[#171B19]"
                >
                  <div>
                    <p className="text-sm font-bold">{rider.name}</p>
                    <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">
                      {rider.vehicleName} • {rider.plateNumber}
                    </p>
                  </div>
                  <div className="flex items-center gap-1 text-xs font-bold text-[#CDA54D]">
                    <Star className="h-3.5 w-3.5 fill-current" />
                    {rider.rating}
                  </div>
                </div>
              ))}
            </div>
          )}

          {bookingNotice && (
            <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/55 p-4">
              <div className="w-full max-w-sm rounded-3xl bg-white p-5 shadow-2xl dark:bg-[#171B19]">
                <h3 className="text-base font-extrabold">Live dispatch unavailable</h3>
                <p className="mt-2 text-xs leading-relaxed text-[#52665A] dark:text-[#AEB7B2]">
                  Estimated fare is {formatCurrencyGhc(estFare)} for {selectedType.name}. Connecting to real drivers requires a live transport dispatch backend.
                </p>
                <button
                  type="button"
                  onClick={() => setBookingNotice(false)}
                  className="mt-4 w-full rounded-2xl bg-[#194D3D] py-2.5 text-xs font-bold text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
                >
                  Close
                </button>
              </div>
            </div>
          )}
        </div>
      )}

      {/* LET'S DRIVE */}
      {view === 'drive' && (
        <div className="space-y-4">
          <div className="rounded-3xl border border-[#DAE2DB] bg-white p-5 dark:border-[#303734] dark:bg-[#171B19]">
            <div className="flex items-center justify-between">
              <div className="flex items-center gap-3">
                <div
                  className={`flex h-12 w-12 items-center justify-center rounded-2xl ${
                    driverOnline
                      ? 'bg-[#194D3D] text-white dark:bg-[#3AA775] dark:text-[#090B0A]'
                      : 'bg-[#F5F7F5] text-[#52665A] dark:bg-[#111A16]'
                  }`}
                >
                  <Compass className="h-6 w-6" />
                </div>
                <div>
                  <p className="text-sm font-extrabold">
                    {driverOnline ? 'You are online (local)' : 'You are offline'}
                  </p>
                  <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">
                    {isDriverRegistered
                      ? 'Vehicle registration saved on device'
                      : 'No vehicle registered yet'}
                  </p>
                </div>
              </div>
              <button
                type="button"
                onClick={() => {
                  setDriverOnline((o) => !o);
                  showToast(
                    !driverOnline
                      ? 'Online toggle saved locally. Live dispatch requires backend.'
                      : 'Driver set offline.',
                    'info'
                  );
                }}
                className={`rounded-xl px-4 py-2 text-xs font-bold ${
                  driverOnline
                    ? 'bg-red-600 text-white'
                    : 'bg-[#194D3D] text-white dark:bg-[#3AA775] dark:text-[#090B0A]'
                }`}
              >
                {driverOnline ? 'Go offline' : 'Go online'}
              </button>
            </div>
            {!isDriverRegistered && (
              <button
                type="button"
                onClick={() => setView('register')}
                className="mt-4 w-full rounded-2xl bg-[#CDA54D] py-3 text-xs font-extrabold text-[#10221B]"
              >
                Register your vehicle
              </button>
            )}
          </div>

          <LeafletMap
            center={GHANA_CENTER}
            zoom={6}
            markers={[{ id: 'hub', position: ACCRA_FALLBACK, label: 'Accra Hub', color: '#194D3D' }]}
            className="h-80 w-full border border-[#DAE2DB] dark:border-[#303734]"
          />

          <div className="rounded-2xl border border-[#DAE2DB] bg-white p-4 text-xs text-[#52665A] dark:border-[#303734] dark:bg-[#171B19] dark:text-[#AEB7B2]">
            Live pickup requests, route turn-by-turn dispatch, and payout settlements are not connected in standalone mode.
          </div>
        </div>
      )}

      {/* REGISTER TRANSPORT */}
      {view === 'register' && (
        <form
          onSubmit={handleRegisterSubmit}
          className="space-y-3.5 rounded-3xl border border-[#DAE2DB] bg-white p-5 shadow-sm dark:border-[#303734] dark:bg-[#171B19]"
        >
          <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">
            Applications are saved locally and appear inside the Staff Workspace under Transportation.
          </p>

          <select
            value={regType}
            onChange={(e) => setRegType(e.target.value)}
            className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3.5 py-2.5 text-sm outline-none dark:border-[#303734] dark:bg-[#111A16]"
          >
            {GHANA_TRANSPORT_TYPES.map((t) => (
              <option key={t.id} value={t.name}>
                {t.name}
              </option>
            ))}
          </select>

          <input
            type="text"
            required
            value={regDriverName}
            onChange={(e) => setRegDriverName(e.target.value)}
            placeholder="Driver full name"
            className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3.5 py-2.5 text-sm outline-none dark:border-[#303734] dark:bg-[#111A16]"
          />
          <input
            type="tel"
            required
            value={regPhone}
            onChange={(e) => setRegPhone(e.target.value)}
            placeholder="Phone number"
            className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3.5 py-2.5 text-sm outline-none dark:border-[#303734] dark:bg-[#111A16]"
          />
          <input
            type="text"
            required
            value={regVehicleName}
            onChange={(e) => setRegVehicleName(e.target.value)}
            placeholder="Vehicle name / color"
            className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3.5 py-2.5 text-sm outline-none dark:border-[#303734] dark:bg-[#111A16]"
          />
          <input
            type="text"
            required
            value={regPlate}
            onChange={(e) => setRegPlate(e.target.value)}
            placeholder="Plate number (e.g. GT 4821-24)"
            className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3.5 py-2.5 text-sm uppercase outline-none dark:border-[#303734] dark:bg-[#111A16]"
          />

          <div className="grid grid-cols-2 gap-2.5">
            <label className="flex h-28 cursor-pointer flex-col items-center justify-center overflow-hidden rounded-2xl border-2 border-dashed border-[#DAE2DB] bg-[#F5F7F5] text-center dark:border-[#303734] dark:bg-[#111A16]">
              {platePhoto ? (
                <img src={platePhoto} alt="Plate" className="h-full w-full object-cover" />
              ) : (
                <>
                  <Camera className="h-5 w-5 text-[#194D3D] dark:text-[#3AA775]" />
                  <span className="mt-1 text-[11px] font-bold text-[#52665A]">Plate photo</span>
                </>
              )}
              <input
                type="file"
                accept="image/*"
                onChange={(e) => handlePickPhoto(e, setPlatePhoto)}
                className="hidden"
              />
            </label>
            <label className="flex h-28 cursor-pointer flex-col items-center justify-center overflow-hidden rounded-2xl border-2 border-dashed border-[#DAE2DB] bg-[#F5F7F5] text-center dark:border-[#303734] dark:bg-[#111A16]">
              {vehiclePhoto ? (
                <img src={vehiclePhoto} alt="Vehicle" className="h-full w-full object-cover" />
              ) : (
                <>
                  <MapPin className="h-5 w-5 text-[#194D3D] dark:text-[#3AA775]" />
                  <span className="mt-1 text-[11px] font-bold text-[#52665A]">Vehicle photo</span>
                </>
              )}
              <input
                type="file"
                accept="image/*"
                onChange={(e) => handlePickPhoto(e, setVehiclePhoto)}
                className="hidden"
              />
            </label>
          </div>

          <button
            type="submit"
            className="flex w-full items-center justify-center gap-2 rounded-2xl bg-[#194D3D] py-3.5 text-sm font-extrabold text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
          >
            <CheckCircle2 className="h-4 w-4" />
            Submit registration
          </button>
        </form>
      )}
    </div>
  );
};

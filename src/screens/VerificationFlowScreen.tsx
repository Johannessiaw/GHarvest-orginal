import React, { useState } from 'react';
import { ArrowLeft, Camera, CheckCircle2, CreditCard, ShieldCheck } from 'lucide-react';
import { GHANA_ID_CARDS } from '../data/catalog';
import { fileToDataUrl } from '../lib/storage';
import { useAuth } from '../context/AuthContext';
import { useStaff } from '../context/StaffContext';
import { useToast } from '../context/ToastContext';

interface VerificationFlowScreenProps {
  onClose: () => void;
}

export const VerificationFlowScreen: React.FC<VerificationFlowScreenProps> = ({ onClose }) => {
  const { currentUser } = useAuth();
  const { submitVerification } = useStaff();
  const { showToast } = useToast();

  const [step, setStep] = useState(0); // 0 selfie, 1 choose ID, 2 front, 3 back, 4 review, 5 done
  const [selectedId, setSelectedId] = useState(GHANA_ID_CARDS[0]);
  const [selfie, setSelfie] = useState<string | undefined>(undefined);
  const [idFront, setIdFront] = useState<string | undefined>(undefined);
  const [idBack, setIdBack] = useState<string | undefined>(undefined);

  const pickImage = async (
    e: React.ChangeEvent<HTMLInputElement>,
    setter: (val: string) => void
  ) => {
    const file = e.target.files?.[0];
    if (!file) return;
    try {
      const dataUrl = await fileToDataUrl(file, 720, 0.72);
      setter(dataUrl);
    } catch {
      showToast('Could not load photo.', 'warning');
    }
  };

  const handleSubmit = () => {
    submitVerification({
      userName: currentUser?.name || 'Johannes',
      userEmail: currentUser?.email || 'guest@gharvest.local',
      idCardType: selectedId.name,
      selfieDataUrl: selfie,
      idFrontDataUrl: idFront,
      idBackDataUrl: idBack,
    });
    setStep(5);
  };

  return (
    <div className="min-h-screen bg-[#F5F7F5] px-4 pb-28 pt-4 dark:bg-[#090B0A]">
      <div className="mb-4 flex items-center gap-3">
        <button
          type="button"
          onClick={step > 0 && step < 5 ? () => setStep((s) => s - 1) : onClose}
          className="flex h-10 w-10 items-center justify-center rounded-xl border border-[#DAE2DB] bg-white dark:border-[#303734] dark:bg-[#171B19]"
        >
          <ArrowLeft className="h-5 w-5" />
        </button>
        <div>
          <h1 className="text-lg font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
            Account verification
          </h1>
          {step < 5 && (
            <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">Step {step + 1} of 5</p>
          )}
        </div>
      </div>

      {step < 5 && (
        <div className="mb-5 flex gap-1.5">
          {[0, 1, 2, 3, 4].map((i) => (
            <div
              key={i}
              className={`h-1.5 flex-1 rounded-full ${
                i <= step ? 'bg-[#194D3D] dark:bg-[#3AA775]' : 'bg-[#DAE2DB] dark:bg-[#303734]'
              }`}
            />
          ))}
        </div>
      )}

      <div className="rounded-3xl border border-[#DAE2DB] bg-white p-5 shadow-sm dark:border-[#303734] dark:bg-[#171B19]">
        {step === 0 && (
          <div className="space-y-4 text-center">
            <h2 className="text-base font-extrabold">Take a live selfie</h2>
            <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">
              Make sure your face is well-lit and clearly visible.
            </p>
            <div className="mx-auto flex h-44 w-44 items-center justify-center overflow-hidden rounded-full border-4 border-dashed border-[#194D3D]/40 bg-[#F5F7F5] dark:bg-[#111A16]">
              {selfie ? (
                <img src={selfie} alt="Selfie preview" className="h-full w-full object-cover" />
              ) : (
                <Camera className="h-10 w-10 text-[#52665A]" />
              )}
            </div>
            <label className="inline-flex cursor-pointer items-center gap-2 rounded-xl bg-[#194D3D]/10 px-4 py-2.5 text-xs font-bold text-[#194D3D] dark:bg-[#3AA775]/15 dark:text-[#3AA775]">
              <Camera className="h-4 w-4" />
              {selfie ? 'Retake selfie' : 'Capture / Upload selfie'}
              <input
                type="file"
                accept="image/*"
                capture="user"
                onChange={(e) => pickImage(e, setSelfie)}
                className="hidden"
              />
            </label>
            <button
              type="button"
              disabled={!selfie}
              onClick={() => setStep(1)}
              className="w-full rounded-2xl bg-[#194D3D] py-3.5 text-sm font-bold text-white disabled:opacity-40 dark:bg-[#3AA775] dark:text-[#090B0A]"
            >
              Continue
            </button>
          </div>
        )}

        {step === 1 && (
          <div className="space-y-3">
            <h2 className="text-base font-extrabold">Choose Ghanaian ID type</h2>
            <div className="space-y-2">
              {GHANA_ID_CARDS.map((card) => (
                <button
                  type="button"
                  key={card.id}
                  onClick={() => setSelectedId(card)}
                  className={`flex w-full items-center gap-3 rounded-2xl border p-3.5 text-left transition ${
                    selectedId.id === card.id
                      ? 'border-[#194D3D] bg-[#194D3D]/5 dark:border-[#3AA775] dark:bg-[#3AA775]/10'
                      : 'border-[#DAE2DB] dark:border-[#303734]'
                  }`}
                >
                  <span className="text-2xl">{card.icon}</span>
                  <div>
                    <p className="text-sm font-bold">{card.name}</p>
                    <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">{card.description}</p>
                  </div>
                </button>
              ))}
            </div>
            <button
              type="button"
              onClick={() => setStep(2)}
              className="mt-2 w-full rounded-2xl bg-[#194D3D] py-3.5 text-sm font-bold text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
            >
              Continue with {selectedId.name}
            </button>
          </div>
        )}

        {step === 2 && (
          <div className="space-y-4 text-center">
            <h2 className="text-base font-extrabold">Front of {selectedId.name}</h2>
            <div className="flex h-44 w-full items-center justify-center overflow-hidden rounded-2xl border-2 border-dashed border-[#194D3D]/50 bg-[#F5F7F5] dark:bg-[#111A16]">
              {idFront ? (
                <img src={idFront} alt="ID Front" className="h-full w-full object-cover" />
              ) : (
                <CreditCard className="h-10 w-10 text-[#52665A]" />
              )}
            </div>
            <label className="inline-flex cursor-pointer items-center gap-2 rounded-xl bg-[#194D3D]/10 px-4 py-2.5 text-xs font-bold text-[#194D3D] dark:bg-[#3AA775]/15 dark:text-[#3AA775]">
              <Camera className="h-4 w-4" />
              {idFront ? 'Replace front photo' : 'Upload front photo'}
              <input
                type="file"
                accept="image/*"
                onChange={(e) => pickImage(e, setIdFront)}
                className="hidden"
              />
            </label>
            <button
              type="button"
              disabled={!idFront}
              onClick={() => setStep(3)}
              className="w-full rounded-2xl bg-[#194D3D] py-3.5 text-sm font-bold text-white disabled:opacity-40 dark:bg-[#3AA775] dark:text-[#090B0A]"
            >
              Continue
            </button>
          </div>
        )}

        {step === 3 && (
          <div className="space-y-4 text-center">
            <h2 className="text-base font-extrabold">Back of {selectedId.name}</h2>
            <div className="flex h-44 w-full items-center justify-center overflow-hidden rounded-2xl border-2 border-dashed border-[#194D3D]/50 bg-[#F5F7F5] dark:bg-[#111A16]">
              {idBack ? (
                <img src={idBack} alt="ID Back" className="h-full w-full object-cover" />
              ) : (
                <CreditCard className="h-10 w-10 text-[#52665A]" />
              )}
            </div>
            <label className="inline-flex cursor-pointer items-center gap-2 rounded-xl bg-[#194D3D]/10 px-4 py-2.5 text-xs font-bold text-[#194D3D] dark:bg-[#3AA775]/15 dark:text-[#3AA775]">
              <Camera className="h-4 w-4" />
              {idBack ? 'Replace back photo' : 'Upload back photo'}
              <input
                type="file"
                accept="image/*"
                onChange={(e) => pickImage(e, setIdBack)}
                className="hidden"
              />
            </label>
            <button
              type="button"
              disabled={!idBack}
              onClick={() => setStep(4)}
              className="w-full rounded-2xl bg-[#194D3D] py-3.5 text-sm font-bold text-white disabled:opacity-40 dark:bg-[#3AA775] dark:text-[#090B0A]"
            >
              Review submission
            </button>
          </div>
        )}

        {step === 4 && (
          <div className="space-y-4">
            <div className="flex items-center gap-2">
              <ShieldCheck className="h-5 w-5 text-[#194D3D] dark:text-[#3AA775]" />
              <h2 className="text-base font-extrabold">Review & Submit</h2>
            </div>
            <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">
              Document type: <span className="font-bold text-[#10221B] dark:text-[#F3F5F4]">{selectedId.name}</span>.
              In standalone mode, your submission is stored on this device for staff review.
            </p>
            <div className="grid grid-cols-3 gap-2">
              {selfie && <img src={selfie} alt="Selfie" className="h-24 w-full rounded-xl object-cover" />}
              {idFront && <img src={idFront} alt="Front" className="h-24 w-full rounded-xl object-cover" />}
              {idBack && <img src={idBack} alt="Back" className="h-24 w-full rounded-xl object-cover" />}
            </div>
            <button
              type="button"
              onClick={handleSubmit}
              className="w-full rounded-2xl bg-[#194D3D] py-3.5 text-sm font-bold text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
            >
              Submit verification
            </button>
          </div>
        )}

        {step === 5 && (
          <div className="space-y-4 py-6 text-center">
            <CheckCircle2 className="mx-auto h-14 w-14 text-[#194D3D] dark:text-[#3AA775]" />
            <h2 className="text-lg font-extrabold">Application Under Review</h2>
            <p className="text-xs leading-relaxed text-[#52665A] dark:text-[#AEB7B2]">
              Your {selectedId.name} verification submission is saved locally. Staff can review and approve it inside the Staff Workspace.
            </p>
            <button
              type="button"
              onClick={onClose}
              className="w-full rounded-2xl bg-[#194D3D] py-3.5 text-sm font-bold text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
            >
              Back to profile
            </button>
          </div>
        )}
      </div>
    </div>
  );
};

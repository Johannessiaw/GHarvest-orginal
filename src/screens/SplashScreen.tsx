import React, { useEffect, useState } from 'react';
import { ArrowRight } from 'lucide-react';
import { SPLASH_SLIDES } from '../data/catalog';

interface SplashScreenProps {
  onGetStarted: () => void;
}

export const SplashScreen: React.FC<SplashScreenProps> = ({ onGetStarted }) => {
  const [index, setIndex] = useState(0);

  useEffect(() => {
    const timer = window.setInterval(() => {
      setIndex((prev) => (prev + 1) % SPLASH_SLIDES.length);
    }, 3000);
    return () => window.clearInterval(timer);
  }, []);

  return (
    <div className="relative flex min-h-screen w-full flex-col justify-between overflow-hidden bg-[#0E3A2C]">
      {SPLASH_SLIDES.map((slide, i) => (
        <img
          key={slide}
          src={slide}
          alt={`GHarvest highlight ${i + 1}`}
          className={`absolute inset-0 h-full w-full object-cover transition-opacity duration-1000 ${
            i === index ? 'opacity-100' : 'opacity-0'
          }`}
        />
      ))}

      <div className="absolute inset-0 bg-gradient-to-b from-[#0E3A2C]/55 via-[#0E3A2C]/45 to-[#091F18]/92" />

      <div className="relative z-10 flex items-center justify-between p-6">
        <div className="flex items-center gap-2.5 rounded-2xl bg-white/15 px-3.5 py-2 backdrop-blur-md">
          <img
            src="/assets/images/gharvestLogo.jpg"
            alt="GHarvest"
            className="h-8 w-8 rounded-xl object-cover"
          />
          <span className="text-sm font-extrabold tracking-wide text-white">GHarvest</span>
        </div>
      </div>

      <div className="relative z-10 mx-auto w-full max-w-md px-6 pb-12 pt-8 text-center">
        <div className="mx-auto mb-5 flex h-24 w-24 items-center justify-center rounded-3xl bg-white p-2 shadow-2xl">
          <img
            src="/assets/images/gharvestLogo.jpg"
            alt="GHarvest logo"
            className="h-full w-full rounded-2xl object-cover"
          />
        </div>

        <h1 className="text-4xl font-extrabold tracking-tight text-white">GHarvest</h1>
        <p className="mt-2 text-base font-medium text-white/90">
          Fresh from Ghana&apos;s farms to your table.
        </p>

        <div className="mt-7 flex items-center justify-center gap-2">
          {SPLASH_SLIDES.map((slide, i) => (
            <button
              type="button"
              key={slide}
              onClick={() => setIndex(i)}
              aria-label={`Show slide ${i + 1}`}
              className={`h-2 rounded-full transition-all ${
                i === index ? 'w-7 bg-[#CDA54D]' : 'w-2 bg-white/45 hover:bg-white/75'
              }`}
            />
          ))}
        </div>

        <button
          type="button"
          onClick={onGetStarted}
          className="mt-8 flex w-full items-center justify-center gap-2 rounded-2xl bg-[#CDA54D] px-6 py-4 text-base font-extrabold text-[#10221B] shadow-xl transition hover:bg-[#d9b462] active:scale-[0.99]"
        >
          Get Started
          <ArrowRight className="h-5 w-5" />
        </button>
      </div>
    </div>
  );
};

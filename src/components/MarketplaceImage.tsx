import React, { useState } from 'react';
import {
  Sprout,
  Wheat,
  Carrot,
  Apple,
  Tractor,
  FlaskConical,
  Map as MapIcon,
  Users,
  ShoppingBasket,
} from 'lucide-react';
import { getProduceImageUrl } from '../data/produceImages';

interface MarketplaceImageProps {
  src?: string;
  alt: string;
  category?: string;
  className?: string;
}

const CATEGORY_STYLE: Record<string, { bg: string; icon: React.FC<{ className?: string }> }> = {
  tubers: { bg: 'from-[#5D4037] to-[#8D6E63]', icon: Sprout },
  cereals: { bg: 'from-[#B8862D] to-[#CDA54D]', icon: Wheat },
  legumes: { bg: 'from-[#4E342E] to-[#795548]', icon: ShoppingBasket },
  vegetables: { bg: 'from-[#194D3D] to-[#2A6A4F]', icon: Carrot },
  fruits: { bg: 'from-[#B45309] to-[#D97706]', icon: Apple },
  staples: { bg: 'from-[#2A6A4F] to-[#3AA775]', icon: Sprout },
  inputs: { bg: 'from-[#0E3A2C] to-[#194D3D]', icon: FlaskConical },
  equipment: { bg: 'from-[#1F2937] to-[#374151]', icon: Tractor },
  rent_land: { bg: 'from-[#194D3D] to-[#4A7C59]', icon: MapIcon },
  extension_officers: { bg: 'from-[#155E75] to-[#0E7490]', icon: Users },
  labourers: { bg: 'from-[#334155] to-[#475569]', icon: Users },
};

export const MarketplaceImage: React.FC<MarketplaceImageProps> = ({
  src,
  alt,
  category = 'vegetables',
  className = 'h-full w-full object-cover',
}) => {
  const [failed, setFailed] = useState(false);
  const imageSrc = src || getProduceImageUrl(alt, category);

  if (imageSrc && !failed) {
    return (
      <img
        src={imageSrc}
        alt={alt}
        className={className}
        loading="lazy"
        onError={() => setFailed(true)}
      />
    );
  }

  const style = CATEGORY_STYLE[category] || CATEGORY_STYLE.vegetables;
  const Icon = style.icon;

  return (
    <div
      className={`flex flex-col items-center justify-center bg-gradient-to-br text-white/95 ${style.bg} ${className}`}
      role="img"
      aria-label={alt}
    >
      <Icon className="h-9 w-9 opacity-90" />
      <span className="mt-1.5 px-2 text-center text-[11px] font-semibold tracking-wide opacity-90 line-clamp-1">
        {alt}
      </span>
    </div>
  );
};

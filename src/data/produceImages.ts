import type { MarketplaceItem } from '../types';

interface ProduceImage {
  file: string;
  category: string;
  aliases?: string[];
  searchTerm?: string;
}

const PRODUCE_IMAGES: ProduceImage[] = [
  { file: 'African star apple (Alasa).jpg', category: 'fruits', aliases: ['African star apple', 'Alasa', 'star apple'] },
  { file: 'Aleefu.jpg', category: 'vegetables' },
  { file: 'Avocado.jpg', category: 'fruits' },
  { file: 'Ayoyo.jpg', category: 'vegetables' },
  { file: 'Bambara beans.jpg', category: 'legumes' },
  { file: 'Banana.jpg', category: 'fruits' },
  { file: 'Beetroot.jpg', category: 'vegetables' },
  { file: 'Brown Maize.jpeg', category: 'cereals', aliases: ['brown maize'], searchTerm: 'maize' },
  { file: 'Cabbage.jpg', category: 'vegetables' },
  { file: 'Carrots.jpg', category: 'vegetables', aliases: ['carrot', 'carrots'] },
  { file: 'Cashew apple.jpg', category: 'fruits' },
  { file: 'Cashew nuts.jpg', category: 'legumes' },
  { file: 'Cassava.jpg', category: 'tubers' },
  { file: 'Coconut.jpg', category: 'fruits' },
  { file: 'Coffee.jpg', category: 'staples' },
  { file: 'Cotton.jpg', category: 'staples' },
  { file: 'Cowpea.jpg', category: 'legumes' },
  { file: 'Cucumber.jpg', category: 'vegetables' },
  { file: 'Eggplant.jpg', category: 'vegetables' },
  { file: 'Fonio.jpg', category: 'cereals' },
  { file: 'Garden eggs.jpg', category: 'vegetables' },
  { file: 'Garlic.jpg', category: 'vegetables' },
  { file: 'Ginger.jpg', category: 'vegetables' },
  { file: 'Green beans.jpg', category: 'legumes' },
  { file: 'Green pepper.jpg', category: 'vegetables' },
  { file: 'Groundnuts.jpg', category: 'legumes', aliases: ['groundnut', 'groundnuts', 'peanuts'] },
  { file: 'Guava.jpg', category: 'fruits' },
  { file: 'Kola nuts.jpg', category: 'staples' },
  { file: 'Kontomire.jpg', category: 'vegetables' },
  { file: 'Lemon.jpg', category: 'fruits' },
  { file: 'Lettuce.jpg', category: 'vegetables' },
  { file: 'Lime.jpg', category: 'fruits' },
  { file: 'Mango.jpg', category: 'fruits', aliases: ['mango', 'mangoes'] },
  { file: 'Millet.jpg', category: 'cereals' },
  { file: 'Oil palm.jpg', category: 'staples' },
  { file: 'Okra.jpg', category: 'vegetables' },
  { file: 'Onions.jpg', category: 'vegetables', aliases: ['onion', 'onions'] },
  { file: 'Orange.jpg', category: 'fruits', aliases: ['orange', 'oranges'] },
  { file: 'Pawpaw.jpg', category: 'fruits', aliases: ['pawpaw', 'papaya'] },
  { file: 'Pepper.jpg', category: 'vegetables' },
  { file: 'Pigeon peas.jpg', category: 'legumes' },
  { file: 'Pineapple.jpg', category: 'fruits' },
  { file: 'Plantain.jpg', category: 'staples' },
  { file: 'Shea nuts.jpg', category: 'staples' },
  { file: 'Soursop.jpg', category: 'fruits' },
  { file: 'Soybeans.jpg', category: 'legumes', aliases: ['soybean', 'soybeans', 'soya'] },
  { file: 'Spring onions.jpg', category: 'vegetables' },
  { file: 'Sugarcane.jpg', category: 'staples' },
  { file: 'Sweet potato.jpg', category: 'tubers' },
  { file: 'Tangerine.jpg', category: 'fruits' },
  { file: 'Tiger nut.jpg', category: 'tubers', aliases: ['tiger nut', 'tiger nuts'] },
  { file: 'Tomatoes.jpg', category: 'vegetables', aliases: ['tomato', 'tomatoes'] },
  { file: 'Turmeric.jpg', category: 'vegetables' },
  { file: 'Watermelon.jpg', category: 'fruits' },
  { file: 'White Maize.jpeg', category: 'cereals', aliases: ['white maize', 'maize'], searchTerm: 'maize' },
  { file: 'Yam.jpg', category: 'tubers', aliases: ['yam', 'yams'] },
  { file: 'cocoyam.jpg', category: 'tubers' },
  { file: 'local rice.jpg', category: 'cereals', aliases: ['local rice', 'rice'] },
  { file: 'sorghum.jpg', category: 'cereals' },
];

const normalize = (value: string) => value.toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim();

export function getProduceImageUrl(title: string, category?: string): string | undefined {
  const normalizedTitle = ` ${normalize(title)} `;
  const matches = PRODUCE_IMAGES.flatMap((image) => {
    if (category && image.category !== category) return [];
    const aliases = image.aliases ?? [image.file.replace(/\.(jpe?g)$/i, '')];
    return aliases
      .map(normalize)
      .filter((alias) => alias && normalizedTitle.includes(` ${alias} `))
      .map((alias) => ({ image, alias }));
  }).sort((a, b) => b.alias.length - a.alias.length);

  return matches[0]
    ? `/assets/images/marketplace/produce/${encodeURIComponent(matches[0].image.file)}`
    : undefined;
}

const DEMO_SALE_DETAILS: Record<string, { priceGhc: number; unit: string }> = {
  tubers: { priceGhc: 45, unit: 'sack' },
  cereals: { priceGhc: 120, unit: 'bag' },
  legumes: { priceGhc: 90, unit: 'bag' },
  vegetables: { priceGhc: 25, unit: 'basket' },
  fruits: { priceGhc: 50, unit: 'crate' },
  staples: { priceGhc: 30, unit: 'bundle' },
};

function toProductTitle(file: string): string {
  return file
    .replace(/\.(jpe?g)$/i, '')
    .replace(/\b[a-z]/g, (letter) => letter.toUpperCase());
}

function toProductId(file: string): string {
  return `produce-demo-${normalize(file.replace(/\.(jpe?g)$/i, '')).replace(/\s+/g, '-')}`;
}

export function createDemoProduceListings(existingItems: MarketplaceItem[]): MarketplaceItem[] {
  return PRODUCE_IMAGES.flatMap((image) => {
    const imageUrl = `/assets/images/marketplace/produce/${encodeURIComponent(image.file)}`;
    const alreadyListed = existingItems.some(
      (item) =>
        item.category === image.category &&
        getProduceImageUrl(item.title, item.category) === imageUrl
    );
    if (alreadyListed) return [];

    const saleDetails = DEMO_SALE_DETAILS[image.category];
    if (!saleDetails) {
      throw new Error(`Missing demo sale details for produce category "${image.category}".`);
    }

    const title = toProductTitle(image.file);
    return [{
      id: toProductId(image.file),
      title,
      category: image.category,
      imageUrl,
      isDemoListing: true,
      priceGhc: saleDetails.priceGhc,
      unit: saleDetails.unit,
      location: 'Techiman (demo)',
      latitude: 7.5844,
      longitude: -1.9393,
      sellerName: 'GHarvest Demo Seller',
      farmerPhone: '',
      distanceKm: 0,
      stockAvailable: 50,
      deliveryEta: 'Sample estimate',
      description: `Demo listing for ${title}. Price, stock, seller, and location are illustrative sample values, not a live offer.`,
      rating: 0,
      tags: ['Demo listing', title],
      isAvailable: true,
    }];
  });
}

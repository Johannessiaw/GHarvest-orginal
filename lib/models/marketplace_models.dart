/// Models for the GHarvest marketplace.
library;

import 'dart:typed_data';

/// A product or service listed for sale on the marketplace.
class MarketplaceItem {
  final String id;
  final String title;
  final String category;
  // categories: tubers | cereals | legumes | vegetables | fruits | staples
  //            | inputs | equipment | rent_land | extension_officers | labourers
  final String? imageUrl;
  final Uint8List? imageBytes; // for user-uploaded produce photos
  final bool isVerified;
  final double priceGhc;
  final String unit;
  final String location;
  final double? latitude;
  final double? longitude;
  final String sellerName;
  final String farmerPhone;
  final double distanceKm;
  final int stockAvailable;
  final String deliveryEta;
  final String description;
  final double rating;
  final List<String> tags;
  final bool isAvailable;

  const MarketplaceItem({
    required this.id,
    required this.title,
    required this.category,
    this.imageUrl,
    this.imageBytes,
    this.isVerified = false,
    required this.priceGhc,
    this.unit = 'unit',
    this.location = '',
    this.latitude,
    this.longitude,
    this.sellerName = '',
    this.farmerPhone = '',
    this.distanceKm = 0,
    this.stockAvailable = 0,
    this.deliveryEta = '24h',
    this.description = '',
    this.rating = 0.0,
    this.tags = const [],
    this.isAvailable = true,
  });

  double get totalPrice => priceGhc;
}

/// A line item in the cart: a product plus the chosen quantity.
class CartItem {
  final MarketplaceItem item;
  final int quantity;

  const CartItem({required this.item, required this.quantity});

  double get lineTotal => item.priceGhc * quantity;
}

/// Lifecycle status of a marketplace order.
enum OrderStatus {
  awaitingPayment,
  escrowHeld,
  confirmed,
  inTransit,
  delivered,
  cancelled;

  String get label {
    switch (this) {
      case OrderStatus.awaitingPayment:
        return 'Payment pending';
      case OrderStatus.escrowHeld:
        return 'Escrow held';
      case OrderStatus.confirmed:
        return 'Confirmed';
      case OrderStatus.inTransit:
        return 'In transit';
      case OrderStatus.delivered:
        return 'Delivered';
      case OrderStatus.cancelled:
        return 'Cancelled';
    }
  }
}

/// A completed checkout order.
class Order {
  final String id;
  final List<CartItem> items;
  final double subtotal;
  final double escrowFee;
  final double total;
  final String paymentMethod;
  final OrderStatus status;
  final DateTime createdAt;

  const Order({
    required this.id,
    required this.items,
    required this.subtotal,
    required this.escrowFee,
    required this.total,
    required this.paymentMethod,
    required this.status,
    required this.createdAt,
  });
}

/// Initial marketplace catalogue available when the app is first installed.
final List<MarketplaceItem> marketplaceItems = [
  // ── Tubers ─────────────────────────────────────────────────────────
  MarketplaceItem(
    id: 'crop-2',
    title: 'Premium Cassava Roots',
    category: 'tubers',
    imageUrl:
        'https://images.unsplash.com/photo-1511689985996-1f5411470f05?auto=format&fit=crop&w=800&q=80',
    isVerified: true,
    priceGhc: 28.00,
    unit: 'bundle',
    location: 'Tema',
    sellerName: 'Auntie Ama',
    farmerPhone: '+233 20 400 5566',
    distanceKm: 8.2,
    stockAvailable: 200,
    deliveryEta: '24h',
    description:
        'High-quality cassava roots ready for processing and distribution.',
    rating: 4.7,
    tags: ['Fresh', 'Reliable', 'Verified'],
  ),
  MarketplaceItem(
    id: 'tuber-2',
    title: 'Premium Pona Yam',
    category: 'tubers',
    imageUrl:
        'https://images.unsplash.com/photo-1567369718461-1d9af563d5fd?auto=format&fit=crop&w=800&q=80',
    isVerified: true,
    priceGhc: 140.00,
    unit: 'bundle',
    location: 'Techiman, Bono East',
    sellerName: 'Kofi Mensah',
    farmerPhone: '+233 55 987 6543',
    distanceKm: 24.6,
    stockAvailable: 40,
    deliveryEta: 'Same day',
    description:
        'Sweet, dry-texture Grade-A yams freshly harvested from the farm.',
    rating: 4.9,
    tags: ['Yam', 'Grade A', 'Premium'],
  ),

  // ── Cereals ────────────────────────────────────────────────────────
  MarketplaceItem(
    id: 'crop-1',
    title: 'Organic Maize Bundle',
    category: 'cereals',
    imageUrl:
        'https://images.unsplash.com/photo-1464965911861-746a04b4bca6?auto=format&fit=crop&w=800&q=80',
    isVerified: true,
    priceGhc: 36.50,
    unit: 'bag',
    location: 'Kumasi',
    sellerName: 'Farmer Kwesi',
    farmerPhone: '+233 24 100 2233',
    distanceKm: 12.4,
    stockAvailable: 120,
    deliveryEta: 'Same day',
    description:
        'Fresh organic maize harvested from trusted smallholder farms.',
    rating: 4.9,
    tags: ['Organic', 'Local', 'High yield'],
  ),
  MarketplaceItem(
    id: 'cereal-2',
    title: 'Fragrant Local Rice',
    category: 'cereals',
    imageUrl:
        'https://images.unsplash.com/photo-1567306226416-28f0efdc88ce?auto=format&fit=crop&w=800&q=80',
    priceGhc: 320.00,
    unit: 'bag',
    location: 'Techiman, Bono East',
    sellerName: 'Beatrice Ansah',
    farmerPhone: '+233 20 888 7766',
    distanceKm: 30.2,
    stockAvailable: 30,
    deliveryEta: '24h',
    description: 'Fragrant long-grain local brown rice from smallholder farms.',
    rating: 4.6,
    tags: ['Rice', 'Local', 'Organic'],
  ),

  // ── Legumes ────────────────────────────────────────────────────────
  MarketplaceItem(
    id: 'legume-1',
    title: 'Red Cowpea Sacks',
    category: 'legumes',
    imageUrl:
        'https://images.unsplash.com/photo-1511690743698-d9d85f2fbf38?auto=format&fit=crop&w=800&q=80',
    isVerified: true,
    priceGhc: 210.00,
    unit: 'sack',
    location: 'Tamale, Northern',
    sellerName: 'Agnes Boateng',
    farmerPhone: '+233 20 888 7766',
    distanceKm: 55.4,
    stockAvailable: 35,
    deliveryEta: '2 days',
    description: 'Cleaned organic cowpeas ready for wholesale and retail.',
    rating: 4.8,
    tags: ['Cowpea', 'Legume', 'Organic'],
  ),
  MarketplaceItem(
    id: 'legume-2',
    title: 'Groundnut Bags',
    category: 'legumes',
    imageUrl:
        'https://images.unsplash.com/photo-1585282263860-9a25d1ea1e16?auto=format&fit=crop&w=800&q=80',
    priceGhc: 165.00,
    unit: 'bag',
    location: 'Bolgatanga',
    sellerName: 'Issah Abubakar',
    farmerPhone: '+233 24 556 7788',
    distanceKm: 62.0,
    stockAvailable: 48,
    deliveryEta: '2 days',
    description: 'Sun-dried groundnuts, clean and sorted for the market.',
    rating: 4.5,
    tags: ['Groundnut', 'Legume'],
  ),

  // ── Vegetables ─────────────────────────────────────────────────────
  MarketplaceItem(
    id: 'crop-4',
    title: 'Fresh Tomatoes Basket',
    category: 'vegetables',
    imageUrl:
        'https://images.unsplash.com/photo-1587300003388-59208cc962cb?auto=format&fit=crop&w=800&q=80',
    isVerified: true,
    priceGhc: 42.00,
    unit: 'basket',
    location: 'Techiman',
    sellerName: 'Ama Mensah',
    farmerPhone: '+233 24 578 9912',
    distanceKm: 22.1,
    stockAvailable: 60,
    deliveryEta: '24h',
    description:
        'Bright, juicy tomatoes grown with sustainable nutrient management.',
    rating: 4.8,
    tags: ['Vegetable', 'Organic'],
  ),
  MarketplaceItem(
    id: 'veg-2',
    title: 'Premium Garden Eggs',
    category: 'vegetables',
    imageUrl:
        'https://images.unsplash.com/photo-1571687949922-e4d6a81df6ff?auto=format&fit=crop&w=800&q=80',
    priceGhc: 9.20,
    unit: 'basket',
    location: 'Cape Coast',
    sellerName: 'Yaw Boateng',
    farmerPhone: '+233 24 889 3344',
    distanceKm: 48.3,
    stockAvailable: 120,
    deliveryEta: 'Same day',
    description: 'Fresh garden eggs grown with organic fertilizers and care.',
    rating: 4.6,
    tags: ['Vegetable', 'Garden Eggs'],
  ),

  // ── Fruits / Staples ───────────────────────────────────────────────
  MarketplaceItem(
    id: 'crop-3',
    title: 'Sweet Plantain Bunch',
    category: 'staples',
    imageUrl:
        'https://images.unsplash.com/photo-1518976024611-4882fca5d246?auto=format&fit=crop&w=800&q=80',
    priceGhc: 18.00,
    unit: 'bunch',
    location: 'Accra',
    sellerName: 'Yaw Boateng',
    farmerPhone: '+233 24 889 3344',
    distanceKm: 5.5,
    stockAvailable: 80,
    deliveryEta: 'Same day',
    description:
        'Mature, sweet plantains ready for both retail and bulk buyers.',
    rating: 4.6,
    tags: ['Fruit', 'Local'],
  ),
  MarketplaceItem(
    id: 'fruit-1',
    title: 'Sweet Kent Mangoes',
    category: 'fruits',
    imageUrl:
        'https://images.unsplash.com/photo-1553279768-865429fa0078?auto=format&fit=crop&w=800&q=80',
    isVerified: true,
    priceGhc: 80.00,
    unit: 'crate',
    location: 'Techiman, Bono East',
    sellerName: 'Abena Sarfo',
    farmerPhone: '+233 24 555 1122',
    distanceKm: 38.7,
    stockAvailable: 80,
    deliveryEta: '24h',
    description: 'Fleshy organic Kent mangoes from certified orchards.',
    rating: 4.8,
    tags: ['Fruit', 'Mango', 'Organic'],
  ),

  // ── Farm Inputs ────────────────────────────────────────────────────
  MarketplaceItem(
    id: 'input-1',
    title: 'NPK Fertilizer 25kg',
    category: 'inputs',
    imageUrl:
        'https://images.unsplash.com/photo-1580674288929-bbd8c2098f6c?auto=format&fit=crop&w=800&q=80',
    isVerified: true,
    priceGhc: 145.00,
    unit: 'bag',
    location: 'Takoradi',
    sellerName: 'Seed & Soil Hub',
    farmerPhone: '+233 20 611 7788',
    distanceKm: 33.6,
    stockAvailable: 50,
    deliveryEta: '2 days',
    description:
        'Balanced fertilizer for higher yields and strong crop growth.',
    rating: 4.8,
    tags: ['Fertilizer', 'High yield'],
  ),
  MarketplaceItem(
    id: 'input-2',
    title: 'Certified Maize Seed Pack',
    category: 'inputs',
    imageUrl:
        'https://images.unsplash.com/photo-1582486530366-89d4fd6361b6?auto=format&fit=crop&w=800&q=80',
    priceGhc: 85.00,
    unit: 'pack',
    location: 'Accra',
    sellerName: 'Green Seed Co.',
    farmerPhone: '+233 24 333 4455',
    distanceKm: 3.1,
    stockAvailable: 150,
    deliveryEta: 'Same day',
    description: 'Certified maize seeds optimized for local soil conditions.',
    rating: 4.6,
    tags: ['Seed', 'Certified', 'Climate smart'],
  ),
  MarketplaceItem(
    id: 'input-3',
    title: 'Organic Compost 10kg',
    category: 'inputs',
    imageUrl:
        'https://images.unsplash.com/photo-1464226184884-fa280b87c399?auto=format&fit=crop&w=800&q=80',
    priceGhc: 30.00,
    unit: 'bag',
    location: 'Kumasi',
    sellerName: 'EcoGrow',
    farmerPhone: '+233 20 700 8899',
    distanceKm: 18.9,
    stockAvailable: 90,
    deliveryEta: '24h',
    description: 'Nutrient-rich compost made from decomposed farm waste.',
    rating: 4.5,
    tags: ['Compost', 'Organic'],
  ),

  // ── Equipment ──────────────────────────────────────────────────────
  MarketplaceItem(
    id: 'equip-1',
    title: 'Tractor Rental / Hour',
    category: 'equipment',
    imageUrl:
        'https://images.unsplash.com/photo-1518640467707-6811f4a6ab73?auto=format&fit=crop&w=800&q=80',
    priceGhc: 220.00,
    unit: 'hour',
    location: 'Ashanti',
    sellerName: 'AgriMachinery Ltd.',
    farmerPhone: '+233 24 900 1122',
    distanceKm: 41.2,
    stockAvailable: 5,
    deliveryEta: 'Book ahead',
    description: 'Reliable tractor rental for land preparation and hauling.',
    rating: 4.5,
    tags: ['Rental', 'Machinery'],
  ),
  MarketplaceItem(
    id: 'equip-2',
    title: 'Harvesting Machine Day Hire',
    category: 'equipment',
    imageUrl:
        'https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?auto=format&fit=crop&w=800&q=80',
    priceGhc: 560.00,
    unit: 'day',
    location: 'Bolgatanga',
    sellerName: 'Harvest Partners',
    farmerPhone: '+233 20 556 6778',
    distanceKm: 78.5,
    stockAvailable: 3,
    deliveryEta: 'Book ahead',
    description: 'Day-long harvesting service with experienced operators.',
    rating: 4.8,
    tags: ['Harvest', 'Service'],
  ),
  MarketplaceItem(
    id: 'equip-3',
    title: 'Water Pump Rental',
    category: 'equipment',
    imageUrl:
        'https://images.unsplash.com/photo-1521618755572-156ae0cdd74d?auto=format&fit=crop&w=800&q=80',
    priceGhc: 95.00,
    unit: 'day',
    location: 'Accra',
    sellerName: 'AquaFarm',
    farmerPhone: '+233 24 112 3344',
    distanceKm: 6.4,
    stockAvailable: 8,
    deliveryEta: '24h',
    description: 'Portable water pump ideal for irrigation and field drainage.',
    rating: 4.4,
    tags: ['Rental', 'Irrigation'],
  ),

  // ── Rent Land ──────────────────────────────────────────────────────
  MarketplaceItem(
    id: 'land-1',
    title: 'Farmland for Lease (1 acre)',
    category: 'rent_land',
    imageUrl:
        'https://images.unsplash.com/photo-1500382017468-9049fed747ef?auto=format&fit=crop&w=800&q=80',
    isVerified: true,
    priceGhc: 850.00,
    unit: 'season',
    location: 'Eastern Region',
    sellerName: 'Asante Land Trust',
    farmerPhone: '+233 20 334 5566',
    distanceKm: 45.0,
    stockAvailable: 4,
    deliveryEta: 'Book ahead',
    description:
        'Prime arable farmland available for seasonal lease with water access.',
    rating: 4.7,
    tags: ['Land', 'Lease', 'Arable'],
  ),

  // ── Extension Officers ─────────────────────────────────────────────
  MarketplaceItem(
    id: 'officer-2',
    title: 'Agronomy Advisory Visit',
    category: 'extension_officers',
    imageUrl:
        'https://images.unsplash.com/photo-1496200186974-4293800e2c20?auto=format&fit=crop&w=800&q=80',
    isVerified: true,
    priceGhc: 120.00,
    unit: 'visit',
    location: 'Northern',
    sellerName: 'Field Agronomists',
    farmerPhone: '+233 24 667 8899',
    distanceKm: 52.8,
    stockAvailable: 7,
    deliveryEta: 'Book ahead',
    description:
        'Expert farm advisory support for crop planning and pest control.',
    rating: 4.7,
    tags: ['Advice', 'Training', 'Extension'],
  ),
  MarketplaceItem(
    id: 'officer-1',
    title: 'Field Vet Consultation',
    category: 'extension_officers',
    imageUrl:
        'https://images.unsplash.com/photo-1576765607924-88a63b3b616f?auto=format&fit=crop&w=800&q=80',
    isVerified: true,
    priceGhc: 90.00,
    unit: 'session',
    location: 'Central',
    sellerName: 'VetCare Ghana',
    farmerPhone: '+233 20 223 4455',
    distanceKm: 15.3,
    stockAvailable: 10,
    deliveryEta: 'Book ahead',
    description: 'On-site livestock health check and treatment plan.',
    rating: 4.9,
    tags: ['Vet', 'Health'],
  ),
  MarketplaceItem(
    id: 'officer-3',
    title: 'Soil Testing Service',
    category: 'extension_officers',
    imageUrl:
        'https://images.unsplash.com/photo-1585670149967-b4f4da88ccba?auto=format&fit=crop&w=800&q=80',
    priceGhc: 60.00,
    unit: 'test',
    location: 'Eastern',
    sellerName: 'SoilLab',
    farmerPhone: '+233 20 889 9911',
    distanceKm: 9.7,
    stockAvailable: 25,
    deliveryEta: '3 days',
    description: 'Comprehensive soil analysis with nutrient recommendations.',
    rating: 4.6,
    tags: ['Soil', 'Analysis'],
  ),
];

/// Category metadata used across the marketplace UI.
class MarketCategoryInfo {
  final String id;
  final String label;
  final String icon;
  final String subtitle;

  const MarketCategoryInfo({
    required this.id,
    required this.label,
    required this.icon,
    required this.subtitle,
  });
}

/// All categories shown in the buy-and-browse flow.
final List<MarketCategoryInfo> marketCategories = [
  MarketCategoryInfo(
    id: 'all',
    label: 'All',
    icon: '🌾',
    subtitle: 'Everything in the market',
  ),
  MarketCategoryInfo(
    id: 'tubers',
    label: 'Tubers',
    icon: '🥔',
    subtitle: 'Yam, Cassava, Cocoyam',
  ),
  MarketCategoryInfo(
    id: 'cereals',
    label: 'Cereals',
    icon: '🌽',
    subtitle: 'Maize, Rice, Millet',
  ),
  MarketCategoryInfo(
    id: 'legumes',
    label: 'Legumes',
    icon: '🫘',
    subtitle: 'Cowpea, Groundnut, Soybean',
  ),
  MarketCategoryInfo(
    id: 'vegetables',
    label: 'Vegetables',
    icon: '🥬',
    subtitle: 'Tomatoes, Garden Eggs, Greens',
  ),
  MarketCategoryInfo(
    id: 'fruits',
    label: 'Fruits',
    icon: '🍑',
    subtitle: 'Mangoes, Oranges, Pineapples',
  ),
  MarketCategoryInfo(
    id: 'staples',
    label: 'Staples',
    icon: '🍌',
    subtitle: 'Plantain, Cocoyam',
  ),
  MarketCategoryInfo(
    id: 'inputs',
    label: 'Inputs',
    icon: '🌱',
    subtitle: 'Seeds, fertilizer & soil care',
  ),
  MarketCategoryInfo(
    id: 'equipment',
    label: 'Equipment',
    icon: '🚜',
    subtitle: 'Machinery & rental services',
  ),
];

/// Secondary categories — services not in the food category grid.
class MarketServiceInfo {
  final String id;
  final String label;
  final String icon;
  final String subtitle;

  const MarketServiceInfo({
    required this.id,
    required this.label,
    required this.icon,
    required this.subtitle,
  });
}

final List<MarketServiceInfo> marketServices = [
  MarketServiceInfo(
    id: 'rent_land',
    label: 'Rent Land',
    icon: '🏞️',
    subtitle: 'Lease farmland for your crops',
  ),
  MarketServiceInfo(
    id: 'extension_officers',
    label: 'Extension Officers',
    icon: '👨‍🌾',
    subtitle: 'Agronomists, vets & soil experts',
  ),
  MarketServiceInfo(
    id: 'labourers',
    label: 'Labourers',
    icon: '👷',
    subtitle: 'Farm hands & seasonal workers',
  ),
];

/// Examples shown below each food category on the buy categories page.
class FoodCategoryExample {
  final String name;
  final String description;

  const FoodCategoryExample({required this.name, required this.description});
}

final Map<String, List<FoodCategoryExample>> foodCategoryExamples = {
  'tubers': [
    const FoodCategoryExample(
      name: 'Yam',
      description: 'Pona, White, Water yam',
    ),
    const FoodCategoryExample(
      name: 'Cassava',
      description: 'Sweet & bitter varieties',
    ),
  ],
  'cereals': [
    const FoodCategoryExample(
      name: 'Maize',
      description: 'White, yellow & quality protein',
    ),
    const FoodCategoryExample(
      name: 'Rice',
      description: 'Local aromatic & polished',
    ),
  ],
  'legumes': [
    const FoodCategoryExample(
      name: 'Cowpea',
      description: 'Red & white varieties',
    ),
    const FoodCategoryExample(
      name: 'Groundnut',
      description: 'Shelled & unshelled',
    ),
  ],
  'vegetables': [
    const FoodCategoryExample(
      name: 'Tomatoes',
      description: 'Fresh market & processing',
    ),
    const FoodCategoryExample(
      name: 'Garden Eggs',
      description: 'Small & large varieties',
    ),
  ],
  'fruits': [
    const FoodCategoryExample(
      name: 'Mangoes',
      description: 'Kent, Keitt & Palmer',
    ),
    const FoodCategoryExample(
      name: 'Oranges',
      description: 'Sweet & juice grade',
    ),
  ],
  'staples': [
    const FoodCategoryExample(
      name: 'Plantain',
      description: 'Ripe & green bunch',
    ),
    const FoodCategoryExample(
      name: 'Cocoyam',
      description: 'Fresh cocoyam corms',
    ),
  ],
};

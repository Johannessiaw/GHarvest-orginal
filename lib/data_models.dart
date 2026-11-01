import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

class ProduceListing {
  final int id;
  final String farmerName;
  final String farmerPhone;
  final String title;
  final String vegetableType;
  final double quantity;
  final double pricePerUnit;
  final String location;
  final String collectionPoint;
  final String description;
  final int trustScore;
  final String? imageUrl;

  const ProduceListing({
    required this.id,
    required this.farmerName,
    required this.farmerPhone,
    required this.title,
    required this.vegetableType,
    required this.quantity,
    required this.pricePerUnit,
    required this.location,
    required this.collectionPoint,
    required this.description,
    required this.trustScore,
    this.imageUrl,
  });
}

const sampleProduceListings = [
  ProduceListing(
    id: 1,
    farmerName: 'Ama Mensah',
    farmerPhone: '+233 24 578 9912',
    title: 'Fresh Ghanaian Tomatoes',
    vegetableType: 'Vegetables',
    quantity: 250,
    pricePerUnit: 12.5,
    location: 'Kumasi',
    collectionPoint: 'Kumasi Central Market',
    description:
        'Bright, juicy tomatoes grown using sustainable nutrient management for premium taste.',
    trustScore: 5,
    imageUrl:
        'https://images.unsplash.com/photo-1587300003388-59208cc962cb?auto=format&fit=crop&w=600&q=80',
  ),
  ProduceListing(
    id: 2,
    farmerName: 'Kojo Owusu',
    farmerPhone: '+233 20 431 6627',
    title: 'Ripe Plantains for Trade',
    vegetableType: 'Fruits',
    quantity: 180,
    pricePerUnit: 10.0,
    location: 'Accra',
    collectionPoint: 'Agbogbloshie Market',
    description:
        'Mature plantains ready for shipment. Ideal for both retail and bulk buyers.',
    trustScore: 4,
    imageUrl:
        'https://images.unsplash.com/photo-1518976024611-4882fca5d246?auto=format&fit=crop&w=600&q=80',
  ),
  ProduceListing(
    id: 3,
    farmerName: 'Nana Adjei',
    farmerPhone: '+233 24 847 2215',
    title: 'Cassava Tubers',
    vegetableType: 'Tubers',
    quantity: 320,
    pricePerUnit: 6.8,
    location: 'Takoradi',
    collectionPoint: 'Takoradi Wet Market',
    description:
        'High-quality cassava tubers delivered fresh from plantation to collection point.',
    trustScore: 4,
    imageUrl:
        'https://images.unsplash.com/photo-1601004890684-d8cbf643f5f2?auto=format&fit=crop&w=600&q=80',
  ),
  ProduceListing(
    id: 4,
    farmerName: 'Afia Kusi',
    farmerPhone: '+233 20 334 5566',
    title: 'Organic Leafy Greens',
    vegetableType: 'Vegetables',
    quantity: 95,
    pricePerUnit: 8.5,
    location: 'Accra',
    collectionPoint: 'Ashaiman Market',
    description:
        'Fresh organic greens harvested this morning for fast delivery.',
    trustScore: 5,
    imageUrl:
        'https://images.unsplash.com/photo-1506806732259-39c2d0268443?auto=format&fit=crop&w=600&q=80',
  ),
  ProduceListing(
    id: 5,
    farmerName: 'Yaw Boateng',
    farmerPhone: '+233 24 889 3344',
    title: 'Premium Garden Eggs',
    vegetableType: 'Vegetables',
    quantity: 120,
    pricePerUnit: 9.2,
    location: 'Cape Coast',
    collectionPoint: 'Cape Coast Market',
    description: 'Fresh garden eggs grown with organic fertilizers and care.',
    trustScore: 5,
    imageUrl:
        'https://images.unsplash.com/photo-1571687949922-e4d6a81df6ff?auto=format&fit=crop&w=600&q=80',
  ),
];

const sampleCereals = [
  ProduceListing(
    id: 2001,
    farmerName: 'Kwame Boakye',
    farmerPhone: '+233241112233',
    title: 'White Maize Sacks',
    vegetableType: 'Cereal',
    quantity: 50.0,
    pricePerUnit: 180.0,
    location: 'Tamale, Northern',
    collectionPoint: 'Tamale Depot',
    description: 'Sun-dried white maize grain, clean and bagged.',
    trustScore: 98,
    imageUrl:
        'https://images.unsplash.com/photo-1501004318641-b39e6451bec6?auto=format&fit=crop&w=600&q=80',
  ),
  ProduceListing(
    id: 2002,
    farmerName: 'Beatrice Ansah',
    farmerPhone: '+233208887766',
    title: 'Organic Local Rice',
    vegetableType: 'Cereal',
    quantity: 30.0,
    pricePerUnit: 320.0,
    location: 'Techiman, Bono East',
    collectionPoint: 'Coop Warehouse',
    description: 'Fragrant long-grain local brown rice.',
    trustScore: 96,
    imageUrl:
        'https://images.unsplash.com/photo-1567306226416-28f0efdc88ce?auto=format&fit=crop&w=600&q=80',
  ),
];

const sampleTubers = [
  ProduceListing(
    id: 2101,
    farmerName: 'Kofi Mensah',
    farmerPhone: '+233559876543',
    title: 'Premium Pona Yam',
    vegetableType: 'Tuber',
    quantity: 40.0,
    pricePerUnit: 140.0,
    location: 'Techiman, Bono East',
    collectionPoint: 'Techiman Market',
    description: 'Sweet, dry texture Grade-A yams.',
    trustScore: 97,
    imageUrl:
        'https://images.unsplash.com/photo-1567369718461-1d9af563d5fd?auto=format&fit=crop&w=600&q=80',
  ),
  ProduceListing(
    id: 2102,
    farmerName: 'Abena Boateng',
    farmerPhone: '+233205554433',
    title: 'Fresh Cassava Sacks',
    vegetableType: 'Tuber',
    quantity: 60.0,
    pricePerUnit: 90.0,
    location: 'Sunyani, Bono',
    collectionPoint: 'Lorry Station',
    description: 'Freshly harvested cassava tubers.',
    trustScore: 95,
    imageUrl:
        'https://images.unsplash.com/photo-1543332164-8c0071bb0a87?auto=format&fit=crop&w=600&q=80',
  ),
];

const sampleWheat = [
  ProduceListing(
    id: 2201,
    farmerName: 'Mary Appiah',
    farmerPhone: '+233205559999',
    title: 'Local Spelt Wheat Sacks',
    vegetableType: 'Wheat',
    quantity: 30.0,
    pricePerUnit: 250.0,
    location: 'Koforidua, Eastern',
    collectionPoint: 'Koforidua Market',
    description: 'High-protein organically grown wheat.',
    trustScore: 98,
    imageUrl:
        'https://images.unsplash.com/photo-1506806732259-39c2d0268443?auto=format&fit=crop&w=600&q=80',
  ),
];

const sampleSeeds = [
  ProduceListing(
    id: 2301,
    farmerName: 'Johannes Aboagye',
    farmerPhone: '+233245556677',
    title: 'Hybrid Maize Seeds',
    vegetableType: 'Seed',
    quantity: 100.0,
    pricePerUnit: 450.0,
    location: 'Techiman, Bono East',
    collectionPoint: 'Extension Station',
    description: 'Certified pest-resistant seeds.',
    trustScore: 99,
    imageUrl:
        'https://images.unsplash.com/photo-1496412705862-e0088f16f791?auto=format&fit=crop&w=600&q=80',
  ),
];

const sampleLegumes = [
  ProduceListing(
    id: 2401,
    farmerName: 'Agnes Boateng',
    farmerPhone: '+233208887766',
    title: 'Red Cowpea Sacks',
    vegetableType: 'Legumes',
    quantity: 35.0,
    pricePerUnit: 210.0,
    location: 'Tamale, Northern',
    collectionPoint: 'Tamale Station',
    description: 'Cleaned organic cowpeas.',
    trustScore: 96,
    imageUrl:
        'https://images.unsplash.com/photo-1511690743698-d9d85f2fbf38?auto=format&fit=crop&w=600&q=80',
  ),
];

const sampleFruits = [
  ProduceListing(
    id: 2501,
    farmerName: 'Abena Sarfo',
    farmerPhone: '+233245551122',
    title: 'Sweet Kent Mangoes',
    vegetableType: 'Fruits',
    quantity: 80.0,
    pricePerUnit: 80.0,
    location: 'Techiman, Bono East',
    collectionPoint: 'Highway Junction',
    description: 'Fleshy organic Kent mangoes.',
    trustScore: 97,
    imageUrl:
        'https://images.unsplash.com/photo-1567306226416-28f0efdc88ce?auto=format&fit=crop&w=600&q=80',
  ),
];

const sampleVegetables = [
  ProduceListing(
    id: 2601,
    farmerName: 'Nana Yaa',
    farmerPhone: '+233244778899',
    title: 'Mixed Leafy Greens',
    vegetableType: 'Vegetables',
    quantity: 120.0,
    pricePerUnit: 9.0,
    location: 'Accra',
    collectionPoint: 'Accra Central Market',
    description: 'Fresh mixed greens harvested this morning.',
    trustScore: 95,
    imageUrl:
        'https://images.unsplash.com/photo-1506806732259-39c2d0268443?auto=format&fit=crop&w=600&q=80',
  ),
  ProduceListing(
    id: 2602,
    farmerName: 'Yaw K.',
    farmerPhone: '+233202334455',
    title: 'Garden Egg Variety',
    vegetableType: 'Vegetables',
    quantity: 90.0,
    pricePerUnit: 8.5,
    location: 'Cape Coast',
    collectionPoint: 'Cape Coast Market',
    description: 'Fresh garden eggs for local buyers.',
    trustScore: 96,
    imageUrl:
        'https://images.unsplash.com/photo-1571687949922-e4d6a81df6ff?auto=format&fit=crop&w=600&q=80',
  ),
];

/// A transport type available in Ghana (e.g. Aboboya, Okada, Tro-tro).
class GhanaTransportType {
  final String id;
  final String name;
  final String description;
  final IconData icon;
  final double baseFareGhc;
  final double farePerKmGhc;
  final double avgSpeedKmh;
  final int seats;
  final String capacity;

  const GhanaTransportType({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.baseFareGhc,
    required this.farePerKmGhc,
    required this.avgSpeedKmh,
    required this.seats,
    required this.capacity,
  });
}

/// All common transport types across Ghana.
const List<GhanaTransportType> ghanaTransportTypes = [
  GhanaTransportType(
    id: 'aboboya',
    name: 'Aboboya',
    description: 'Motorised tricycle used to haul produce & goods across town.',
    icon: Icons.electric_moped,
    baseFareGhc: 5.0,
    farePerKmGhc: 2.0,
    avgSpeedKmh: 30,
    seats: 1,
    capacity: '500 kg',
  ),
  GhanaTransportType(
    id: 'okada',
    name: 'Okada (Motorbike)',
    description:
        'Fast bike courier ideal for urgent deliveries and market runs.',
    icon: Icons.two_wheeler,
    baseFareGhc: 4.0,
    farePerKmGhc: 1.5,
    avgSpeedKmh: 45,
    seats: 1,
    capacity: '50 kg',
  ),
  GhanaTransportType(
    id: 'trotro',
    name: 'Tro-tro (Shared Minibus)',
    description: 'Affordable shared minibus connecting towns and communities.',
    icon: Icons.directions_bus,
    baseFareGhc: 3.0,
    farePerKmGhc: 0.8,
    avgSpeedKmh: 40,
    seats: 15,
    capacity: '2,000 kg',
  ),
  GhanaTransportType(
    id: 'taxi',
    name: 'Taxi',
    description: 'Private sedan for comfortable point-to-point travel.',
    icon: Icons.local_taxi,
    baseFareGhc: 6.0,
    farePerKmGhc: 2.5,
    avgSpeedKmh: 40,
    seats: 4,
    capacity: '150 kg',
  ),
  GhanaTransportType(
    id: 'pickup',
    name: 'Pickup Truck',
    description: 'Open-back truck for produce and farm equipment transport.',
    icon: Icons.local_shipping,
    baseFareGhc: 10.0,
    farePerKmGhc: 3.0,
    avgSpeedKmh: 45,
    seats: 3,
    capacity: '1,500 kg',
  ),
  GhanaTransportType(
    id: 'cargo',
    name: 'Cargo Truck',
    description: 'Heavy truck for bulk farm produce across regions.',
    icon: Icons.fire_truck,
    baseFareGhc: 25.0,
    farePerKmGhc: 5.0,
    avgSpeedKmh: 50,
    seats: 2,
    capacity: '10,000 kg',
  ),
  GhanaTransportType(
    id: 'bicycle',
    name: 'Bicycle Courier',
    description: 'Eco-friendly courier for short-distance quick deliveries.',
    icon: Icons.pedal_bike,
    baseFareGhc: 2.0,
    farePerKmGhc: 1.0,
    avgSpeedKmh: 15,
    seats: 1,
    capacity: '20 kg',
  ),
  GhanaTransportType(
    id: 'boat',
    name: 'Boat / Ferry',
    description: 'Water transport along Volta Lake and coastal routes.',
    icon: Icons.directions_boat,
    baseFareGhc: 8.0,
    farePerKmGhc: 1.2,
    avgSpeedKmh: 25,
    seats: 30,
    capacity: '4,000 kg',
  ),
  GhanaTransportType(
    id: 'mini_van',
    name: 'Mini Van',
    description: 'Versatile van for mixed goods and passenger runs.',
    icon: Icons.airport_shuttle,
    baseFareGhc: 12.0,
    farePerKmGhc: 2.2,
    avgSpeedKmh: 45,
    seats: 8,
    capacity: '1,000 kg',
  ),
];

/// A registered transport rider / driver profile.
class RiderProfile {
  final String id;
  final String name;
  final String phone;
  final String photoUrl;
  final String transportTypeId;
  final String vehicleName;
  final String plateNumber;
  final String vehiclePhotoUrl;
  final double rating;
  final int trips;
  final String status; // available | busy | offline
  final LatLng location;
  final bool isVerified;

  const RiderProfile({
    required this.id,
    required this.name,
    required this.phone,
    required this.photoUrl,
    required this.transportTypeId,
    required this.vehicleName,
    required this.plateNumber,
    required this.vehiclePhotoUrl,
    required this.rating,
    required this.trips,
    required this.status,
    required this.location,
    this.isVerified = false,
  });
}

/// Seeded rider records for offline UI testing; not live driver availability.
const List<RiderProfile> sampleRiders = [
  RiderProfile(
    id: 'r1',
    name: 'Kwame Asante',
    phone: '+233 24 123 8899',
    photoUrl:
        'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?auto=format&fit=crop&w=400&q=80',
    transportTypeId: 'aboboya',
    vehicleName: 'Aboboya (Yellow/Green)',
    plateNumber: 'GT 4821-19',
    vehiclePhotoUrl:
        'https://images.unsplash.com/photo-1579154204601-01588f351e67?auto=format&fit=crop&w=600&q=80',
    rating: 4.8,
    trips: 412,
    status: 'available',
    location: LatLng(5.6080, -0.2050),
    isVerified: true,
  ),
  RiderProfile(
    id: 'r2',
    name: 'Ama Serwaa',
    phone: '+233 20 556 1122',
    photoUrl:
        'https://images.unsplash.com/photo-1494790108377-be9c29b29330?auto=format&fit=crop&w=400&q=80',
    transportTypeId: 'aboboya',
    vehicleName: 'Aboboya (Red/Black)',
    plateNumber: 'GR 2108-21',
    vehiclePhotoUrl:
        'https://images.unsplash.com/photo-1568605117036-5fe5e7bab0b7?auto=format&fit=crop&w=600&q=80',
    rating: 4.6,
    trips: 287,
    status: 'available',
    location: LatLng(5.6120, -0.2120),
  ),
  RiderProfile(
    id: 'r3',
    name: 'Yaw Boateng',
    phone: '+233 55 778 3344',
    photoUrl:
        'https://images.unsplash.com/photo-1500648767791-00dcc994a43e?auto=format&fit=crop&w=400&q=80',
    transportTypeId: 'okada',
    vehicleName: 'Honda CG125',
    plateNumber: 'M-1723 GR',
    vehiclePhotoUrl:
        'https://images.unsplash.com/photo-1558981403-c5f9899a28bc?auto=format&fit=crop&w=600&q=80',
    rating: 4.9,
    trips: 621,
    status: 'available',
    location: LatLng(5.6010, -0.1980),
    isVerified: true,
  ),
  RiderProfile(
    id: 'r4',
    name: 'Kojo Mensah',
    phone: '+233 24 900 4455',
    photoUrl:
        'https://images.unsplash.com/photo-1531427186611-ecfd6d936c79?auto=format&fit=crop&w=400&q=80',
    transportTypeId: 'trotro',
    vehicleName: 'Tro-tro "Akwaaba"',
    plateNumber: 'GW 3321-17',
    vehiclePhotoUrl:
        'https://images.unsplash.com/photo-1544620347-c4fd4a3d5957?auto=format&fit=crop&w=600&q=80',
    rating: 4.5,
    trips: 189,
    status: 'available',
    location: LatLng(5.6150, -0.2200),
  ),
  RiderProfile(
    id: 'r5',
    name: 'Abena Owusu',
    phone: '+233 20 334 9900',
    photoUrl:
        'https://images.unsplash.com/photo-1438761681033-6461ffad8d80?auto=format&fit=crop&w=400&q=80',
    transportTypeId: 'pickup',
    vehicleName: 'Nissan Navara Pickup',
    plateNumber: 'GT 4455-19',
    vehiclePhotoUrl:
        'https://images.unsplash.com/photo-1583267746897-2cf415887172?auto=format&fit=crop&w=600&q=80',
    rating: 4.7,
    trips: 356,
    status: 'available',
    location: LatLng(5.5960, -0.1850),
    isVerified: true,
  ),
  RiderProfile(
    id: 'r6',
    name: 'Issah Iddrisu',
    phone: '+233 55 112 6677',
    photoUrl:
        'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?auto=format&fit=crop&w=400&q=80',
    transportTypeId: 'cargo',
    vehicleName: 'MAN 12-ton Cargo Truck',
    plateNumber: 'GN 7712-20',
    vehiclePhotoUrl:
        'https://images.unsplash.com/photo-1519003722824-194d4455a60c?auto=format&fit=crop&w=600&q=80',
    rating: 4.4,
    trips: 132,
    status: 'available',
    location: LatLng(5.6200, -0.2300),
  ),
];

/// A GPS-anchored destination preset for routing.
class GhanaDestination {
  final String name;
  final LatLng location;
  final String region;

  const GhanaDestination({
    required this.name,
    required this.location,
    required this.region,
  });
}

/// Popular destinations across Ghana for quick routing.
const List<GhanaDestination> ghanaDestinations = [
  GhanaDestination(
    name: 'Accra Central Market',
    location: LatLng(5.5475, -0.2078),
    region: 'Greater Accra',
  ),
  GhanaDestination(
    name: 'Makola Market',
    location: LatLng(5.5486, -0.2080),
    region: 'Greater Accra',
  ),
  GhanaDestination(
    name: 'Kumasi Central Market',
    location: LatLng(6.6846, -1.6242),
    region: 'Ashanti',
  ),
  GhanaDestination(
    name: 'Kejetia Market',
    location: LatLng(6.6920, -1.6230),
    region: 'Ashanti',
  ),
  GhanaDestination(
    name: 'Takoradi Market Circle',
    location: LatLng(4.8927, -1.7543),
    region: 'Western',
  ),
  GhanaDestination(
    name: 'Tamale Aboabo Market',
    location: LatLng(9.4046, -0.8467),
    region: 'Northern',
  ),
  GhanaDestination(
    name: 'Techiman Market',
    location: LatLng(7.5844, -1.9393),
    region: 'Bono East',
  ),
  GhanaDestination(
    name: 'Cape Coast Market',
    location: LatLng(5.1035, -1.2466),
    region: 'Central',
  ),
];

class TransportOption {
  final String title;
  final String transportType;
  final String distance;
  final String eta;

  const TransportOption({
    required this.title,
    required this.transportType,
    required this.distance,
    required this.eta,
  });
}

const sampleTransportOptions = [
  TransportOption(
    title: 'Accra Tro-Tro',
    transportType: 'Shared minibus',
    distance: '1.2 km',
    eta: '7 mins',
  ),
  TransportOption(
    title: 'Kumasi Motorbike',
    transportType: 'Bike courier',
    distance: '2.8 km',
    eta: '12 mins',
  ),
  TransportOption(
    title: 'Techiman Pickup',
    transportType: 'Cargo truck',
    distance: '4.6 km',
    eta: '18 mins',
  ),
];

class ActivityItem {
  final String title;
  final String subtitle;
  final String timestamp;

  const ActivityItem({
    required this.title,
    required this.subtitle,
    required this.timestamp,
  });
}

const sampleActivities = [
  ActivityItem(
    title: 'Produce offer accepted',
    subtitle: 'Your cassava order was confirmed by a buyer in Accra.',
    timestamp: '12 min ago',
  ),
  ActivityItem(
    title: 'New transport match',
    subtitle: 'A motorbike courier is ready to collect your goods.',
    timestamp: '1 hr ago',
  ),
  ActivityItem(
    title: 'Staff review completed',
    subtitle: 'Marketplace listing has been approved for distribution.',
    timestamp: 'Today',
  ),
];

/// Models and data for the account verification flow.
library;

/// A valid government-issued ID card accepted in Ghana.
class GhanaIdCard {
  final String id;
  final String name;
  final String description;
  final String icon; // emoji

  const GhanaIdCard({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
  });
}

/// All valid ID cards in Ghana that users can select for verification.
const List<GhanaIdCard> ghanaIdCards = [
  GhanaIdCard(
    id: 'ghana_card',
    name: 'Ghana Card',
    description: 'National Identity Card (GhanaCard)',
    icon: '🪪',
  ),
  GhanaIdCard(
    id: 'passport',
    name: 'Passport',
    description: 'Ghanaian Passport',
    icon: '📘',
  ),
  GhanaIdCard(
    id: 'voters',
    name: "Voter's ID",
    description: 'Electoral Commission Voter ID',
    icon: '🗳️',
  ),
  GhanaIdCard(
    id: 'drivers',
    name: "Driver's License",
    description: 'DVLA Driver & Vehicle License',
    icon: '🚗',
  ),
  GhanaIdCard(
    id: 'nhis',
    name: 'NHIS Card',
    description: 'National Health Insurance Scheme',
    icon: '🏥',
  ),
  GhanaIdCard(
    id: 'ssnit',
    name: 'SSNIT Card',
    description: 'Social Security & National Insurance Trust',
    icon: '🏦',
  ),
];

/// The current state of a verification submission.
enum VerificationStatus { notSubmitted, pending, verified }

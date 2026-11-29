import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/models/marketplace_models.dart';
import 'package:gharvest/services/ai_bridge_service.dart';
import 'package:gharvest/state/marketplace_controller.dart';
import 'package:image_picker/image_picker.dart';

/// Sell produce screen — upload produce details with photo capture.
class MarketplaceSellScreen extends StatefulWidget {
  const MarketplaceSellScreen({super.key});

  @override
  State<MarketplaceSellScreen> createState() => _MarketplaceSellScreenState();
}

class _MarketplaceSellScreenState extends State<MarketplaceSellScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _priceController = TextEditingController();
  final _quantityController = TextEditingController();
  final _locationController = TextEditingController();
  final _descriptionController = TextEditingController();

  String _selectedCategory = 'tubers';
  String _selectedUnit = 'bag';
  Uint8List? _imageBytes;
  bool _isSubmitting = false;
  bool _isSuggesting = false;
  final _aiBridge = GHarvestAiBridge();

  static const _categories = [
    ('tubers', 'Tubers', '🥔'),
    ('cereals', 'Cereals', '🌽'),
    ('legumes', 'Legumes', '🫘'),
    ('vegetables', 'Vegetables', '🥬'),
    ('fruits', 'Fruits', '🍑'),
    ('staples', 'Staples', '🍌'),
  ];

  static const _units = [
    'bag',
    'bundle',
    'basket',
    'bunch',
    'crate',
    'sack',
    'kg',
    'ton',
  ];

  @override
  void dispose() {
    _aiBridge.dispose();
    _titleController.dispose();
    _priceController.dispose();
    _quantityController.dispose();
    _locationController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1024,
        imageQuality: 80,
      );
      if (picked == null) return;
      if (!mounted) return;

      if (kIsWeb) {
        // For web, read bytes
        final bytes = await picked.readAsBytes();
        setState(() => _imageBytes = bytes);
      } else {
        final file = File(picked.path);
        final bytes = await file.readAsBytes();
        setState(() => _imageBytes = bytes);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Photo captured successfully!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not capture photo. Try again.')),
        );
      }
    }
  }

  Future<void> _suggestFromPhoto() async {
    final image = _imageBytes;
    if (image == null || _isSuggesting) return;
    setState(() => _isSuggesting = true);
    try {
      final suggestion = await _aiBridge.suggestListingFromPhoto(image);
      if (!mounted) return;
      _titleController.text = suggestion['crop']!;
      _descriptionController.text = suggestion['description']!;
      if (_categories.any(
        (category) => category.$1 == suggestion['category'],
      )) {
        setState(() => _selectedCategory = suggestion['category']!);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('AI suggestions added. Review them before publishing.'),
        ),
      );
    } on AiBridgeException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _isSuggesting = false);
    }
  }

  Future<void> _submitListing() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    final controller = context.read<MarketplaceController>();
    final title = _titleController.text.trim();
    final price = double.tryParse(_priceController.text.trim()) ?? 0;
    final quantity = int.tryParse(_quantityController.text.trim()) ?? 0;
    final location = _locationController.text.trim().isEmpty
        ? 'Accra, Ghana'
        : _locationController.text.trim();
    final description = _descriptionController.text.trim().isEmpty
        ? 'Fresh produce from the farm.'
        : _descriptionController.text.trim();

    final newItem = MarketplaceItem(
      id: 'user-${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      category: _selectedCategory,
      imageBytes: _imageBytes,
      isVerified: false,
      priceGhc: price,
      unit: _selectedUnit,
      location: location,
      sellerName: 'You (your listing)',
      farmerPhone: '',
      distanceKm: 0,
      stockAvailable: quantity,
      deliveryEta: '24h',
      description: description,
      rating: 0.0,
      tags: ['Fresh', 'Local'],
    );

    try {
      await controller.publishUserListing(newItem);
      if (!mounted) return;
      controller.goHome();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your produce is now visible in the marketplace.'),
          backgroundColor: Colors.green,
        ),
      );
    } on AiBridgeException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Listing was not published: ${error.message}'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Sell Your Produce',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              'Upload your harvest details and connect with buyers instantly.',
              style: TextStyle(color: AppColors.muted, fontSize: 15),
            ),
            const SizedBox(height: 24),

            // ── Photo capture section ──
            const Text(
              'Produce Photo',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () => _showImageSourcePicker(),
              child: Container(
                height: 180,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: _imageBytes != null
                        ? AppColors.primary
                        : AppColors.border,
                    width: 2,
                  ),
                ),
                child: _imageBytes != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.memory(
                          _imageBytes!,
                          fit: BoxFit.cover,
                          width: double.infinity,
                        ),
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.camera_alt_outlined,
                            size: 48,
                            color: AppColors.muted,
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Tap to take or upload a photo',
                            style: TextStyle(color: AppColors.muted),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Showcase your produce quality',
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
            if (_imageBytes != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextButton.icon(
                  onPressed: () => setState(() => _imageBytes = null),
                  icon: const Icon(Icons.close, size: 18),
                  label: const Text('Remove photo'),
                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                ),
              ),

            if (_imageBytes != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _isSuggesting ? null : _suggestFromPhoto,
                  icon: _isSuggesting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome_outlined),
                  label: Text(
                    _isSuggesting
                        ? 'Analyzing photo...'
                        : 'Suggest details with Google AI',
                  ),
                ),
              ),

            const SizedBox(height: 20),

            // ── Produce title ──
            TextFormField(
              controller: _titleController,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter produce name' : null,
              decoration: InputDecoration(
                labelText: 'Produce Name *',
                hintText: 'e.g. Fresh Organic Tomatoes',
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),

            const SizedBox(height: 16),

            // ── Category dropdown ──
            DropdownButtonFormField<String>(
              initialValue: _selectedCategory,
              decoration: InputDecoration(
                labelText: 'Category *',
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
              items: _categories.map((c) {
                return DropdownMenuItem(
                  value: c.$1,
                  child: Text('${c.$3}  ${c.$2}'),
                );
              }).toList(),
              onChanged: (v) {
                if (v != null) setState(() => _selectedCategory = v);
              },
            ),

            const SizedBox(height: 16),

            // ── Price + Unit row ──
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    controller: _priceController,
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return 'Enter price';
                      if (double.tryParse(v.trim()) == null) return 'Invalid';
                      return null;
                    },
                    decoration: InputDecoration(
                      labelText: 'Price (GH₵) *',
                      prefixText: 'GH₵ ',
                      filled: true,
                      fillColor: AppColors.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 1,
                  child: DropdownButtonFormField<String>(
                    initialValue: _selectedUnit,
                    decoration: InputDecoration(
                      labelText: 'Unit',
                      filled: true,
                      fillColor: AppColors.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    items: _units.map((u) {
                      return DropdownMenuItem(value: u, child: Text(u));
                    }).toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedUnit = v);
                    },
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // ── Quantity ──
            TextFormField(
              controller: _quantityController,
              keyboardType: TextInputType.number,
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'Enter quantity';
                if (int.tryParse(v.trim()) == null) return 'Invalid number';
                return null;
              },
              decoration: InputDecoration(
                labelText: 'Quantity Available *',
                hintText: 'e.g. 50',
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),

            const SizedBox(height: 16),

            // ── Location ──
            TextFormField(
              controller: _locationController,
              decoration: InputDecoration(
                labelText: 'Location',
                hintText: 'e.g. Kumasi, Ashanti Region',
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),

            const SizedBox(height: 16),

            // ── Description ──
            TextFormField(
              controller: _descriptionController,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: 'Description',
                hintText: 'Describe your produce quality, harvest date, etc.',
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),

            const SizedBox(height: 28),

            // ── Submit button ──
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: _isSubmitting ? null : _submitListing,
              child: _isSubmitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'List for Sale',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  void _showImageSourcePicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Add Produce Photo',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: _SourceButton(
                      icon: Icons.camera_alt,
                      label: 'Camera',
                      onTap: () {
                        Navigator.pop(ctx);
                        _pickImage(ImageSource.camera);
                      },
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _SourceButton(
                      icon: Icons.photo_library,
                      label: 'Gallery',
                      onTap: () {
                        Navigator.pop(ctx);
                        _pickImage(ImageSource.gallery);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceButton extends StatelessWidget {
  const _SourceButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Column(
            children: [
              Icon(icon, size: 36, color: AppColors.primary),
              const SizedBox(height: 10),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

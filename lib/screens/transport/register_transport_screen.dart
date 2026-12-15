import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/data_models.dart';
import 'package:gharvest/screens/transport/driver_tracking_screen.dart';
import 'package:gharvest/services/staff_operations_service.dart';
import 'package:gharvest/services/transport_tracking_service.dart';
import 'package:image_picker/image_picker.dart';

/// Register a new transport service with live plate + vehicle photos.
class RegisterTransportScreen extends StatefulWidget {
  const RegisterTransportScreen({super.key});

  @override
  State<RegisterTransportScreen> createState() =>
      _RegisterTransportScreenState();
}

class _RegisterTransportScreenState extends State<RegisterTransportScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _plateController = TextEditingController();
  final _vehicleNameController = TextEditingController();

  String _selectedType = 'aboboya';
  Uint8List? _plateImageBytes;
  Uint8List? _vehicleImageBytes;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _plateController.dispose();
    _vehicleNameController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source, bool isPlate) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1024,
        imageQuality: 80,
      );
      if (picked == null) return;
      if (!mounted) return;

      final bytes = await (kIsWeb
          ? picked.readAsBytes()
          : File(picked.path).readAsBytes());
      if (!mounted) return;

      setState(() {
        if (isPlate) {
          _plateImageBytes = bytes;
        } else {
          _vehicleImageBytes = bytes;
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isPlate ? 'Plate photo captured!' : 'Vehicle photo captured!',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not capture photo. Try again.')),
      );
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);
    try {
      await TransportTrackingService.instance.registerDriver(
        name: _nameController.text.trim(),
        phone: _phoneController.text.trim(),
        vehicleType: _selectedType,
        vehicleName: _vehicleNameController.text.trim(),
        plateNumber: _plateController.text.trim().toUpperCase(),
      );
      StaffOperationsService.instance.submitTransportRequest(
        StaffTransportRequest(
          id: 'transport-${DateTime.now().microsecondsSinceEpoch}',
          driverName: _nameController.text.trim(),
          phone: _phoneController.text.trim(),
          vehicleType: _selectedType,
          vehicleName: _vehicleNameController.text.trim(),
          plateNumber: _plateController.text.trim().toUpperCase(),
          plateImageBytes: _plateImageBytes,
          vehicleImageBytes: _vehicleImageBytes,
          submittedAt: DateTime.now(),
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Transport application submitted to the tracking server. Location sharing starts after staff approval.',
          ),
        ),
      );
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const DriverTrackingScreen()),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not submit transport details: $error')),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Register Transport'),
        backgroundColor: AppColors.primary,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Add your transport service',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              const Text(
                'Register your transport service to request driver approval.',
                style: TextStyle(color: AppColors.muted, fontSize: 15),
              ),
              const SizedBox(height: 8),
              const Text(
                'Driver details are sent for staff approval. Photos stay in this form and are not uploaded to the tracking server.',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),

              // ── Transport type ──
              DropdownButtonFormField<String>(
                initialValue: _selectedType,
                decoration: InputDecoration(
                  labelText: 'Transport type *',
                  filled: true,
                  fillColor: AppColors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
                items: ghanaTransportTypes
                    .map(
                      (t) => DropdownMenuItem(value: t.id, child: Text(t.name)),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedType = v);
                },
              ),

              const SizedBox(height: 16),

              // ── Driver name ──
              TextFormField(
                controller: _nameController,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter your name' : null,
                decoration: InputDecoration(
                  labelText: 'Driver name *',
                  filled: true,
                  fillColor: AppColors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // ── Phone ──
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter your phone' : null,
                decoration: InputDecoration(
                  labelText: 'Phone number *',
                  hintText: '+233 24 123 4567',
                  filled: true,
                  fillColor: AppColors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // ── Vehicle name ──
              TextFormField(
                controller: _vehicleNameController,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Enter vehicle name'
                    : null,
                decoration: InputDecoration(
                  labelText: 'Vehicle name *',
                  hintText: 'e.g. Aboboya (Yellow/Green)',
                  filled: true,
                  fillColor: AppColors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // ── Plate number ──
              TextFormField(
                controller: _plateController,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Enter plate number'
                    : null,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: 'Plate number *',
                  hintText: 'e.g. GT 4821-19',
                  filled: true,
                  fillColor: AppColors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // ── Plate photo ──
              const Text(
                'Plate photo',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              _PhotoCaptureBox(
                label: 'Capture your number plate',
                imageBytes: _plateImageBytes,
                onTap: () => _showImageSourcePicker(isPlate: true),
              ),
              const SizedBox(height: 16),

              // ── Vehicle photo ──
              const Text(
                'Vehicle photo',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              _PhotoCaptureBox(
                label: 'Capture your vehicle',
                imageBytes: _vehicleImageBytes,
                onTap: () => _showImageSourcePicker(isPlate: false),
              ),

              const SizedBox(height: 28),

              // ── Submit ──
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: _isSubmitting ? null : _submit,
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
                        'Submit for verification',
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
      ),
    );
  }

  void _showImageSourcePicker({required bool isPlate}) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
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
                'Choose photo source',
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
                        _pickImage(ImageSource.camera, isPlate);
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
                        _pickImage(ImageSource.gallery, isPlate);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhotoCaptureBox extends StatelessWidget {
  const _PhotoCaptureBox({
    required this.label,
    required this.imageBytes,
    required this.onTap,
  });

  final String label;
  final Uint8List? imageBytes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 150,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: imageBytes != null ? AppColors.primary : AppColors.border,
            width: 2,
          ),
        ),
        child: imageBytes != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.memory(
                  imageBytes!,
                  fit: BoxFit.cover,
                  width: double.infinity,
                ),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.camera_alt_outlined,
                    size: 42,
                    color: AppColors.muted,
                  ),
                  const SizedBox(height: 8),
                  Text(label, style: const TextStyle(color: AppColors.muted)),
                ],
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

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/services/transport_tracking_service.dart';
import 'package:image_picker/image_picker.dart';

class ProviderRegistrationScreen extends StatefulWidget {
  const ProviderRegistrationScreen({super.key});

  @override
  State<ProviderRegistrationScreen> createState() =>
      _ProviderRegistrationScreenState();
}

class _ProviderRegistrationScreenState
    extends State<ProviderRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _identityNumberController = TextEditingController();
  final _licenseController = TextEditingController();
  final _addressController = TextEditingController();
  final _operatingAreaController = TextEditingController();
  final _regionsController = TextEditingController();
  final _routesController = TextEditingController();
  final _goodsController = TextEditingController();
  final _makeController = TextEditingController();
  final _modelController = TextEditingController();
  final _colorController = TextEditingController();
  final _plateController = TextEditingController();
  final _yearController = TextEditingController();
  final _cargoCapacityController = TextEditingController();
  final _cargoVolumeController = TextEditingController();
  final _passengerCapacityController = TextEditingController();

  String _registrationType = 'driver';
  String _identityType = 'Ghana Card';
  String _vehicleType = 'pickup';
  String _schedule = 'scheduled';
  final Set<String> _roles = {'driver'};
  bool _multiplePickup = false;
  bool _returnTrip = false;
  bool _isSubmitting = false;
  final Map<String, Uint8List> _documents = {};

  @override
  void dispose() {
    for (final controller in [
      _nameController,
      _phoneController,
      _identityNumberController,
      _licenseController,
      _addressController,
      _operatingAreaController,
      _regionsController,
      _routesController,
      _goodsController,
      _makeController,
      _modelController,
      _colorController,
      _plateController,
      _yearController,
      _cargoCapacityController,
      _cargoVolumeController,
      _passengerCapacityController,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _captureDocument(String documentType) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        imageQuality: 82,
      );
      if (picked == null || !mounted) return;
      final bytes = await (kIsWeb
          ? picked.readAsBytes()
          : File(picked.path).readAsBytes());
      if (!mounted) return;
      setState(() => _documents[documentType] = bytes);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not capture the document.')),
        );
      }
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_roles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one provider role.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final documents = _documents.entries
          .map(
            (entry) => {
              'document_type': entry.key,
              'mime_type': 'image/jpeg',
              'data_base64': base64Encode(entry.value),
            },
          )
          .toList();
      final applicationId = await TransportTrackingService.instance
          .registerProvider(
            registrationType: _registrationType,
            roles: _roles.toList(),
            name: _nameController.text.trim(),
            phone: _phoneController.text.trim(),
            identityType: _identityType,
            identityNumber: _identityNumberController.text.trim(),
            drivingLicense: _licenseController.text.trim(),
            address: _addressController.text.trim(),
            operatingArea: _operatingAreaController.text.trim(),
            operatingRegions: _regionsController.text.trim(),
            preferredRoutes: _routesController.text.trim(),
            goodsTypes: _goodsController.text.trim(),
            multiplePickup: _multiplePickup,
            returnTrip: _returnTrip,
            schedule: _schedule,
            vehicles: [
              {
                'vehicle_type': _vehicleType,
                'make': _makeController.text.trim(),
                'model': _modelController.text.trim(),
                'color': _colorController.text.trim(),
                'plate_number': _plateController.text.trim(),
                'year': int.tryParse(_yearController.text.trim()),
                'cargo_capacity': double.tryParse(
                  _cargoCapacityController.text.trim(),
                ),
                'cargo_volume': double.tryParse(
                  _cargoVolumeController.text.trim(),
                ),
                'passenger_capacity': int.tryParse(
                  _passengerCapacityController.text.trim(),
                ),
              },
            ],
            documents: documents,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Application $applicationId submitted for staff review.',
          ),
        ),
      );
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not submit application: $error')),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Register Means of Transport'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Provider and vehicle verification',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Submit your details and documents for authorised staff review.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              _sectionTitle('Registration type'),
              DropdownButtonFormField<String>(
                initialValue: _registrationType,
                decoration: _fieldDecoration('I am registering as'),
                items: const [
                  DropdownMenuItem(value: 'driver', child: Text('A driver')),
                  DropdownMenuItem(
                    value: 'vehicle_owner',
                    child: Text('A vehicle owner'),
                  ),
                  DropdownMenuItem(
                    value: 'transport_company',
                    child: Text('A transport company'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _registrationType = value);
                  }
                },
              ),
              const SizedBox(height: 16),
              _sectionTitle('Roles'),
              ...[
                ('driver', 'Driver'),
                ('vehicle_owner', 'Vehicle owner'),
                ('transport_company', 'Transport company'),
              ].map(
                (role) => CheckboxListTile(
                  value: _roles.contains(role.$1),
                  title: Text(role.$2),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (selected) {
                    setState(() {
                      if (selected == true) {
                        _roles.add(role.$1);
                      } else {
                        _roles.remove(role.$1);
                      }
                    });
                  },
                ),
              ),
              const SizedBox(height: 16),
              _sectionTitle('Provider information'),
              _textField(_nameController, 'Full name'),
              const SizedBox(height: 12),
              _textField(
                _phoneController,
                'Phone number',
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _identityType,
                decoration: _fieldDecoration('Identity document'),
                items: const [
                  DropdownMenuItem(
                    value: 'Ghana Card',
                    child: Text('Ghana Card'),
                  ),
                  DropdownMenuItem(value: 'Passport', child: Text('Passport')),
                  DropdownMenuItem(
                    value: 'Driver Licence',
                    child: Text('Driver Licence'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _identityType = value);
                },
              ),
              const SizedBox(height: 12),
              _textField(
                _identityNumberController,
                'Identity number',
                obscureText: true,
              ),
              const SizedBox(height: 12),
              _textField(
                _licenseController,
                'Driving licence number',
                requiredValue: false,
              ),
              const SizedBox(height: 12),
              _textField(_addressController, 'Address', requiredValue: false),
              const SizedBox(height: 12),
              _textField(_operatingAreaController, 'Operating area'),
              const SizedBox(height: 24),
              _sectionTitle('Vehicle profile'),
              DropdownButtonFormField<String>(
                initialValue: _vehicleType,
                decoration: _fieldDecoration('Vehicle type'),
                items: const [
                  DropdownMenuItem(value: 'pickup', child: Text('Pickup')),
                  DropdownMenuItem(value: 'cargo', child: Text('Cargo truck')),
                  DropdownMenuItem(value: 'truck', child: Text('Truck')),
                  DropdownMenuItem(
                    value: 'refrigerated',
                    child: Text('Refrigerated vehicle'),
                  ),
                  DropdownMenuItem(
                    value: 'special',
                    child: Text('Special-purpose vehicle'),
                  ),
                  DropdownMenuItem(value: 'okada', child: Text('Motorcycle')),
                  DropdownMenuItem(value: 'aboboya', child: Text('Aboboyaa')),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _vehicleType = value);
                },
              ),
              const SizedBox(height: 12),
              _textField(_makeController, 'Make'),
              const SizedBox(height: 12),
              _textField(_modelController, 'Model'),
              const SizedBox(height: 12),
              _textField(_colorController, 'Colour'),
              const SizedBox(height: 12),
              _textField(_plateController, 'Registration number'),
              const SizedBox(height: 12),
              _textField(
                _yearController,
                'Year',
                keyboardType: TextInputType.number,
                requiredValue: false,
              ),
              const SizedBox(height: 12),
              _textField(
                _cargoCapacityController,
                'Cargo capacity',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                requiredValue: false,
              ),
              const SizedBox(height: 12),
              _textField(
                _cargoVolumeController,
                'Cargo volume',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                requiredValue: false,
              ),
              const SizedBox(height: 12),
              _textField(
                _passengerCapacityController,
                'Passenger capacity',
                keyboardType: TextInputType.number,
                requiredValue: false,
              ),
              const SizedBox(height: 24),
              _sectionTitle('Operating preferences'),
              _textField(
                _regionsController,
                'Operating regions',
                requiredValue: false,
              ),
              const SizedBox(height: 12),
              _textField(
                _routesController,
                'Preferred routes',
                requiredValue: false,
              ),
              const SizedBox(height: 12),
              _textField(
                _goodsController,
                'Goods transported',
                requiredValue: false,
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                value: _multiplePickup,
                title: const Text('Multiple pickup capability'),
                contentPadding: EdgeInsets.zero,
                onChanged: (value) => setState(() => _multiplePickup = value),
              ),
              SwitchListTile(
                value: _returnTrip,
                title: const Text('Return-trip availability'),
                contentPadding: EdgeInsets.zero,
                onChanged: (value) => setState(() => _returnTrip = value),
              ),
              DropdownButtonFormField<String>(
                initialValue: _schedule,
                decoration: _fieldDecoration('Availability'),
                items: const [
                  DropdownMenuItem(
                    value: 'scheduled',
                    child: Text('Scheduled jobs'),
                  ),
                  DropdownMenuItem(value: 'urgent', child: Text('Urgent jobs')),
                  DropdownMenuItem(
                    value: 'both',
                    child: Text('Scheduled and urgent jobs'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _schedule = value);
                },
              ),
              const SizedBox(height: 24),
              _sectionTitle('Verification documents'),
              _DocumentCapture(
                label: 'Identity document',
                captured: _documents.containsKey('identity'),
                onTap: () => _captureDocument('identity'),
              ),
              const SizedBox(height: 10),
              _DocumentCapture(
                label: 'Driving licence',
                captured: _documents.containsKey('driving_license'),
                onTap: () => _captureDocument('driving_license'),
              ),
              const SizedBox(height: 10),
              _DocumentCapture(
                label: 'Ownership or compliance document',
                captured: _documents.containsKey('ownership'),
                onTap: () => _captureDocument('ownership'),
              ),
              const SizedBox(height: 10),
              _DocumentCapture(
                label: 'Vehicle photograph',
                captured: _documents.containsKey('vehicle_photo'),
                onTap: () => _captureDocument('vehicle_photo'),
              ),
              const SizedBox(height: 10),
              _DocumentCapture(
                label: 'Number plate photograph',
                captured: _documents.containsKey('plate_photo'),
                onTap: () => _captureDocument('plate_photo'),
              ),
              const SizedBox(height: 28),
              FilledButton(
                onPressed: _isSubmitting ? null : _submit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  backgroundColor: AppColors.primary,
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Submit for staff review'),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      title,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
    ),
  );

  InputDecoration _fieldDecoration(String label) => InputDecoration(
    labelText: label,
    filled: true,
    fillColor: AppColors.surface,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
  );

  Widget _textField(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
    bool obscureText = false,
    bool requiredValue = true,
  }) => TextFormField(
    controller: controller,
    keyboardType: keyboardType,
    obscureText: obscureText,
    validator: (value) =>
        requiredValue && (value == null || value.trim().isEmpty)
        ? 'Enter $label'
        : null,
    decoration: _fieldDecoration(label),
  );
}

class _DocumentCapture extends StatelessWidget {
  const _DocumentCapture({
    required this.label,
    required this.captured,
    required this.onTap,
  });

  final String label;
  final bool captured;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: captured
          ? AppColors.primary.withValues(alpha: .08)
          : theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(
                captured ? Icons.check_circle : Icons.camera_alt_outlined,
                color: captured
                    ? AppColors.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  captured ? '$label captured' : label,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

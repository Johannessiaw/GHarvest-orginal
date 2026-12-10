import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/models/verification_models.dart';
import 'package:gharvest/services/staff_operations_service.dart';
import 'package:image_picker/image_picker.dart';

/// A professional, multi-step account verification flow:
///
/// 1. Capture a live selfie
/// 2. Choose a valid Ghanaian ID card
/// 3. Capture front & back of the ID with a rectangular guide
/// 4. Review summary with editing
/// 5. Submit → "Application under review"
class VerificationFlowScreen extends StatefulWidget {
  const VerificationFlowScreen({super.key});

  @override
  State<VerificationFlowScreen> createState() => _VerificationFlowScreenState();
}

class _VerificationFlowScreenState extends State<VerificationFlowScreen> {
  int _step = 0;
  bool _submitted = false;

  Uint8List? _selfieBytes;
  Uint8List? _idFrontBytes;
  Uint8List? _idBackBytes;

  String? _selectedIdType;
  bool _frontCaptured = false;
  bool _backCaptured = false;

  // Editable summary fields.
  String _fullName = '';
  String _idNumber = '';
  String _dob = '';
  String _address = '';

  static const List<String> _stepTitles = [
    'Take a Live Selfie',
    'Choose Your ID',
    'ID — Front',
    'ID — Back',
    'Review & Submit',
  ];

  Future<void> _capture(
    ImageSource source,
    void Function(Uint8List?) setFn,
  ) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1280,
        imageQuality: 80,
      );
      if (picked == null) return;
      if (!mounted) return;
      final bytes = await picked.readAsBytes();
      setFn(bytes);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not capture image. Try again.')),
      );
    }
  }

  void _next() {
    if (_step == 0 && _selfieBytes == null) {
      _toast('Please take a selfie first.');
      return;
    }
    if (_step == 1 && _selectedIdType == null) {
      _toast('Please select an ID card.');
      return;
    }
    if (_step == 2 && !_frontCaptured) {
      _toast('Please capture the front of your ID.');
      return;
    }
    if (_step == 3 && !_backCaptured) {
      _toast('Please capture the back of your ID.');
      return;
    }
    setState(() => _step++);
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  void _submit() {
    if (_fullName.trim().isEmpty ||
        _idNumber.trim().isEmpty ||
        _dob.trim().isEmpty ||
        _address.trim().isEmpty) {
      _toast('Please complete all the summary fields.');
      return;
    }
    StaffOperationsService.instance.submitVerificationRequest(
      StaffVerificationRequest(
        fullName: _fullName.trim(),
        idType: _selectedIdType!,
        idNumber: _idNumber.trim(),
        dateOfBirth: _dob.trim(),
        address: _address.trim(),
        selfieBytes: _selfieBytes!,
        idFrontBytes: _idFrontBytes!,
        idBackBytes: _idBackBytes!,
        submittedAt: DateTime.now(),
      ),
    );
    setState(() => _submitted = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          _submitted
              ? 'Verification'
              : _stepTitles[_step].length > 24
              ? _stepTitles[_step]
              : _stepTitles[_step],
        ),
        backgroundColor: AppColors.primary,
        leading: _submitted
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: _step > 0
                    ? () => setState(() => _step--)
                    : () => Navigator.pop(context),
              ),
      ),
      body: _submitted ? _buildSubmitted() : _buildStepper(),
    );
  }

  // ── Progress stepper top ──
  Widget _buildStepper() {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildProgressBar(),
            const SizedBox(height: 24),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: KeyedSubtree(
                key: ValueKey(_step),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildStepContent(),
                    const SizedBox(height: 24),
                    _buildNextButton(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressBar() {
    return Row(
      children: List.generate(_stepTitles.length, (i) {
        final done = i <= _step;
        return Expanded(
          child: Container(
            height: 6,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: done ? AppColors.primary : AppColors.border,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildStepContent() {
    switch (_step) {
      case 0:
        return _buildSelfieStep();
      case 1:
        return _buildIdSelectStep();
      case 2:
        return _buildIdCaptureStep(front: true);
      case 3:
        return _buildIdCaptureStep(front: false);
      case 4:
        return _buildSummaryStep();
      default:
        return _buildSelfieStep();
    }
  }

  Widget _buildNextButton() {
    if (_step == _stepTitles.length - 1) {
      return FilledButton.icon(
        onPressed: _submit,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          minimumSize: const Size.fromHeight(54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        icon: const Icon(Icons.check_circle_outline),
        label: const Text(
          'Submit Application',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      );
    }
    return FilledButton.icon(
      onPressed: _next,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      icon: const Icon(Icons.arrow_forward),
      label: Text(
        _step == 0 ? 'Next' : 'Next',
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
    );
  }

  // ── Step 0: Live selfie ──
  Widget _buildSelfieStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Step 1 of 5',
          style: TextStyle(color: AppColors.muted, fontSize: 13),
        ),
        const SizedBox(height: 6),
        const Text(
          'Take a live picture of yourself',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'This helps us confirm it is really you. Your photo is used only for verification.',
          style: TextStyle(color: AppColors.muted, fontSize: 14),
        ),
        const SizedBox(height: 20),
        Container(
          height: 260,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border, width: 2),
          ),
          child: _selfieBytes != null
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.memory(
                    _selfieBytes!,
                    fit: BoxFit.cover,
                    width: double.infinity,
                  ),
                )
              : const Center(
                  child: Icon(
                    Icons.face_retouching_natural,
                    size: 72,
                    color: AppColors.muted,
                  ),
                ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => _capture(ImageSource.camera, (b) {
            setState(() => _selfieBytes = b);
          }),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          icon: const Icon(Icons.camera_alt),
          label: const Text('Capture Selfie'),
        ),
        if (_selfieBytes != null) ...[
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => _capture(ImageSource.gallery, (b) {
              setState(() => _selfieBytes = b);
            }),
            icon: const Icon(Icons.upload_file),
            label: const Text('Upload from gallery'),
          ),
        ],
      ],
    );
  }

  // ── Step 1: Choose ID ──
  Widget _buildIdSelectStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Step 2 of 5',
          style: TextStyle(color: AppColors.muted, fontSize: 13),
        ),
        const SizedBox(height: 6),
        const Text(
          'Choose a valid ID card (Ghana)',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'Select the ID you will use. You will capture its front and back next.',
          style: TextStyle(color: AppColors.muted, fontSize: 14),
        ),
        const SizedBox(height: 20),
        ...ghanaIdCards.map(
          (card) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _IdCardOption(
              card: card,
              selected: _selectedIdType == card.id,
              onTap: () => setState(() => _selectedIdType = card.id),
            ),
          ),
        ),
      ],
    );
  }

  // ── Steps 2 & 3: ID front/back with rectangular guide ──
  Widget _buildIdCaptureStep({required bool front}) {
    final bytes = front ? _idFrontBytes : _idBackBytes;
    final captured = front ? _frontCaptured : _backCaptured;
    final label = front ? 'Front' : 'Back';
    final selected = ghanaIdCards.firstWhere(
      (c) => c.id == _selectedIdType,
      orElse: () => ghanaIdCards.first,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Step ${_step + 1} of 5',
          style: const TextStyle(color: AppColors.muted, fontSize: 13),
        ),
        const SizedBox(height: 6),
        Text(
          'Capture the $label of your ${selected.name}',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'Align your ID inside the rectangular guide for a perfect capture.',
          style: TextStyle(color: AppColors.muted, fontSize: 14),
        ),
        const SizedBox(height: 20),
        // Rectangular guide with capture guide overlay
        AspectRatio(
          aspectRatio: 1.7,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.secondary,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (bytes != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.memory(bytes, fit: BoxFit.cover),
                  ),
                // Rectangular guide overlay
                Center(
                  child: Container(
                    width: MediaQuery.of(context).size.width * 0.72,
                    height: MediaQuery.of(context).size.width * 0.42,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 3),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: bytes == null
                        ? const Center(
                            child: Text(
                              'Place ID here',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 16,
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
                if (bytes == null)
                  Positioned(
                    top: 12,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        '📷 Live preview',
                        style: TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => _capture(ImageSource.camera, (b) {
            setState(() {
              if (front) {
                _idFrontBytes = b;
                _frontCaptured = true;
              } else {
                _idBackBytes = b;
                _backCaptured = true;
              }
            });
          }),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          icon: const Icon(Icons.camera_alt),
          label: Text('Capture $label of ID'),
        ),
        if (captured) ...[
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => _capture(ImageSource.gallery, (b) {
              setState(() {
                if (front) {
                  _idFrontBytes = b;
                  _frontCaptured = true;
                } else {
                  _idBackBytes = b;
                  _backCaptured = true;
                }
              });
            }),
            icon: const Icon(Icons.upload_file),
            label: const Text('Upload from gallery'),
          ),
        ],
      ],
    );
  }

  // ── Step 4: Summary with editing ──
  Widget _buildSummaryStep() {
    final selected = ghanaIdCards.firstWhere(
      (c) => c.id == _selectedIdType,
      orElse: () => ghanaIdCards.first,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Step 5 of 5',
          style: TextStyle(color: AppColors.muted, fontSize: 13),
        ),
        const SizedBox(height: 6),
        const Text(
          'Review & edit your details',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'Confirm everything looks correct before submitting.',
          style: TextStyle(color: AppColors.muted, fontSize: 14),
        ),
        const SizedBox(height: 20),

        // Selfie preview
        Row(
          children: [
            _thumbnail(_selfieBytes, 'Selfie'),
            const SizedBox(width: 12),
            _thumbnail(_idFrontBytes, 'ID Front'),
            const SizedBox(width: 12),
            _thumbnail(_idBackBytes, 'ID Back'),
          ],
        ),
        const SizedBox(height: 20),

        // ID type
        Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: ListTile(
            leading: Text(selected.icon, style: const TextStyle(fontSize: 24)),
            title: const Text('ID Card', style: TextStyle(fontSize: 13)),
            subtitle: Text(
              selected.name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            trailing: TextButton(
              onPressed: () => setState(() => _step = 1),
              child: const Text('Edit'),
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Editable fields
        _summaryField(
          label: 'Full name',
          value: _fullName,
          hint: 'Enter your full legal name',
          onChanged: (v) => _fullName = v,
        ),
        const SizedBox(height: 12),
        _summaryField(
          label: 'ID number',
          value: _idNumber,
          hint: 'Enter the number on your ID',
          onChanged: (v) => _idNumber = v,
        ),
        const SizedBox(height: 12),
        _summaryField(
          label: 'Date of birth',
          value: _dob,
          hint: 'e.g. 12/05/1990',
          onChanged: (v) => _dob = v,
        ),
        const SizedBox(height: 12),
        _summaryField(
          label: 'Home address',
          value: _address,
          hint: 'e.g. Accra, Ghana',
          onChanged: (v) => _address = v,
        ),
      ],
    );
  }

  Widget _thumbnail(Uint8List? bytes, String label) {
    return Expanded(
      child: Container(
        height: 84,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: bytes != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(11),
                child: Image.memory(bytes, fit: BoxFit.cover),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.image_not_supported_outlined,
                    color: AppColors.muted,
                    size: 20,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _summaryField({
    required String label,
    required String value,
    required String hint,
    required ValueChanged<String> onChanged,
  }) {
    return TextFormField(
      initialValue: value,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }

  // ── Submitted / under review ──
  Widget _buildSubmitted() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.hourglass_top,
                size: 52,
                color: AppColors.accent,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Application Under Review',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            const Text(
              "We have received your verification documents. Our team is reviewing them now.\n\nYou'll see a red verified tick on your profile once approved.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 15,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 28),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text('Back to Profile'),
            ),
          ],
        ),
      ),
    );
  }
}

class _IdCardOption extends StatelessWidget {
  const _IdCardOption({
    required this.card,
    required this.selected,
    required this.onTap,
  });

  final GhanaIdCard card;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.08)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Text(card.icon, style: const TextStyle(fontSize: 28)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    card.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    card.description,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              selected ? Icons.check_circle : Icons.radio_button_unchecked,
              color: selected ? AppColors.primary : AppColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}

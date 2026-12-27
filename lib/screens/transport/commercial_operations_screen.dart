import 'package:flutter/material.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/services/backend_api_service.dart';
import 'package:gharvest/services/transport_tracking_service.dart';

class CommercialOperationsScreen extends StatefulWidget {
  const CommercialOperationsScreen({super.key});

  @override
  State<CommercialOperationsScreen> createState() =>
      _CommercialOperationsScreenState();
}

class _CommercialOperationsScreenState
    extends State<CommercialOperationsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _cropController = TextEditingController();
  final _quantityController = TextEditingController();
  final _unitController = TextEditingController(text: 'bags');
  final _destinationController = TextEditingController();
  final List<_AllocationDraft> _allocations = [];
  List<_ListingOption> _listings = const [];
  List<CommercialOperationResult> _operations = const [];
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _addAllocation();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _cropController.dispose();
    _quantityController.dispose();
    _unitController.dispose();
    _destinationController.dispose();
    for (final allocation in _allocations) {
      allocation.quantityController.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final bridge = GHarvestBackendApi();
      final listingResponse = await bridge.listListings();
      final rows = listingResponse['results'];
      final listings = rows is List
          ? rows
                .whereType<Map>()
                .map(
                  (row) =>
                      _ListingOption.fromJson(Map<String, dynamic>.from(row)),
                )
                .toList()
          : const <_ListingOption>[];
      final operations = await TransportTrackingService.instance
          .getCommercialOperations();
      if (!mounted) return;
      setState(() {
        _listings = listings;
        _operations = operations;
      });
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not load operations: $error');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _addAllocation() {
    setState(() {
      _allocations.add(_AllocationDraft());
    });
  }

  void _removeAllocation(int index) {
    if (_allocations.length <= 1) return;
    setState(() {
      _allocations[index].quantityController.dispose();
      _allocations.removeAt(index);
    });
  }

  Future<void> _create() async {
    if (!_formKey.currentState!.validate()) return;
    if (_allocations.any(
      (allocation) =>
          allocation.listingId == null ||
          allocation.quantityController.text.trim().isEmpty,
    )) {
      setState(() => _error = 'Complete every farmer allocation.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      await TransportTrackingService.instance.createCommercialOperation(
        name: _nameController.text.trim(),
        crop: _cropController.text.trim(),
        requestedQuantity: double.parse(_quantityController.text.trim()),
        unit: _unitController.text.trim(),
        destination: _destinationController.text.trim(),
        allocations: _allocations
            .map(
              (allocation) => {
                'listing_id': allocation.listingId,
                'quantity': double.parse(
                  allocation.quantityController.text.trim(),
                ),
              },
            )
            .toList(),
      );
      if (!mounted) return;
      _nameController.clear();
      _cropController.clear();
      _quantityController.clear();
      _destinationController.clear();
      await _load();
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = 'Could not create commercial operation: $error',
        );
      }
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
        title: const Text('Commercial Logistics'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    'Multi-farm procurement',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Create one parent operation containing multiple farmer allocations and pickup locations.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _field(_nameController, 'Operation name'),
                        const SizedBox(height: 12),
                        _field(_cropController, 'Crop'),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: _field(
                                _quantityController,
                                'Requested quantity',
                                number: true,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(child: _field(_unitController, 'Unit')),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _field(_destinationController, 'Delivery destination'),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Farmer allocations',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: _addAllocation,
                              icon: const Icon(Icons.add),
                              label: const Text('Add farm'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ..._allocations.asMap().entries.map(
                          (entry) => _AllocationForm(
                            index: entry.key,
                            draft: entry.value,
                            listings: _listings,
                            canRemove: _allocations.length > 1,
                            onRemove: () => _removeAllocation(entry.key),
                          ),
                        ),
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: _isSubmitting ? null : _create,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            backgroundColor: AppColors.primary,
                          ),
                          child: Text(
                            _isSubmitting
                                ? 'Creating operation...'
                                : 'Create procurement operation',
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF0EE),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Color(0xFF9D3B34)),
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  Text(
                    'Operations',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_operations.isEmpty)
                    const Text('No commercial operations have been created.')
                  else
                    ..._operations.map(
                      (operation) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _OperationCard(operation: operation),
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool number = false,
  }) => TextFormField(
    controller: controller,
    keyboardType: number
        ? const TextInputType.numberWithOptions(decimal: true)
        : null,
    validator: (value) =>
        value == null || value.trim().isEmpty ? 'Enter $label' : null,
    decoration: InputDecoration(
      labelText: label,
      filled: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    ),
  );
}

class _AllocationDraft {
  final TextEditingController quantityController = TextEditingController();
  String? listingId;
}

class _AllocationForm extends StatelessWidget {
  const _AllocationForm({
    required this.index,
    required this.draft,
    required this.listings,
    required this.canRemove,
    required this.onRemove,
  });

  final int index;
  final _AllocationDraft draft;
  final List<_ListingOption> listings;
  final bool canRemove;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Farm ${index + 1}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              if (canRemove)
                IconButton(
                  tooltip: 'Remove farm',
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline),
                ),
            ],
          ),
          DropdownButtonFormField<String>(
            initialValue: draft.listingId,
            decoration: const InputDecoration(
              labelText: 'Produce listing',
              filled: true,
              border: InputBorder.none,
            ),
            items: listings
                .map(
                  (listing) => DropdownMenuItem(
                    value: listing.id,
                    child: Text(
                      '${listing.crop} · ${listing.market}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (value) => draft.listingId = value,
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: draft.quantityController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Allocated quantity',
              filled: true,
              border: InputBorder.none,
            ),
          ),
        ],
      ),
    );
  }
}

class _OperationCard extends StatelessWidget {
  const _OperationCard({required this.operation});

  final CommercialOperationResult operation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = operation.summary;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            operation.name,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            '${operation.crop} · ${operation.destination}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _SummaryChip(
                label: 'Requested',
                value: summary['requested'] ?? 0,
                unit: operation.unit,
              ),
              _SummaryChip(
                label: 'Confirmed',
                value: summary['confirmed'] ?? 0,
                unit: operation.unit,
              ),
              _SummaryChip(
                label: 'Collected',
                value: summary['collected'] ?? 0,
                unit: operation.unit,
              ),
              _SummaryChip(
                label: 'In transit',
                value: summary['in_transit'] ?? 0,
                unit: operation.unit,
              ),
              _SummaryChip(
                label: 'Delivered',
                value: summary['delivered'] ?? 0,
                unit: operation.unit,
              ),
              _SummaryChip(
                label: 'Outstanding',
                value: summary['outstanding'] ?? 0,
                unit: operation.unit,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({
    required this.label,
    required this.value,
    required this.unit,
  });

  final String label;
  final double value;
  final String unit;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: AppColors.primary.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      '$label ${value.toStringAsFixed(value % 1 == 0 ? 0 : 1)} $unit',
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
    ),
  );
}

class _ListingOption {
  const _ListingOption({
    required this.id,
    required this.crop,
    required this.market,
  });

  final String id;
  final String crop;
  final String market;

  factory _ListingOption.fromJson(Map<String, dynamic> json) => _ListingOption(
    id: json['id'] as String,
    crop: json['crop'] as String,
    market: json['market'] as String,
  );
}

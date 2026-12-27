import 'package:flutter/material.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/models/marketplace_models.dart';
import 'package:gharvest/screens/transport/commercial_operations_screen.dart';
import 'package:gharvest/services/backend_api_service.dart';
import 'package:gharvest/services/transport_tracking_service.dart';
import 'package:gharvest/state/marketplace_controller.dart';
import 'package:provider/provider.dart';

class SeekTransportationScreen extends StatefulWidget {
  const SeekTransportationScreen({super.key});

  @override
  State<SeekTransportationScreen> createState() =>
      _SeekTransportationScreenState();
}

class _SeekTransportationScreenState extends State<SeekTransportationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _originController = TextEditingController();
  final _destinationController = TextEditingController();
  final _produceController = TextEditingController();
  final _quantityController = TextEditingController();
  final _unitController = TextEditingController(text: 'bags');

  String _sourceType = 'listing';
  String? _selectedListingId;
  String? _selectedOrderId;
  List<_ServerOrder> _serverOrders = const [];
  bool _isLoadingOrders = false;
  bool _isSubmitting = false;
  TransportRequestResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  @override
  void dispose() {
    _originController.dispose();
    _destinationController.dispose();
    _produceController.dispose();
    _quantityController.dispose();
    _unitController.dispose();
    super.dispose();
  }

  Future<void> _loadOrders() async {
    setState(() => _isLoadingOrders = true);
    try {
      final response = await GHarvestBackendApi().listOrders();
      final rows = response['orders'];
      if (rows is! List) {
        throw const BackendApiException('The server returned invalid orders.');
      }
      final orders = rows
          .whereType<Map>()
          .map((row) => _ServerOrder.fromJson(Map<String, dynamic>.from(row)))
          .toList();
      if (mounted) setState(() => _serverOrders = orders);
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not load orders: $error');
    } finally {
      if (mounted) setState(() => _isLoadingOrders = false);
    }
  }

  void _selectListing(MarketplaceItem item) {
    setState(() {
      _selectedListingId = item.id;
      _originController.text = item.location;
      _produceController.text = item.title;
      _quantityController.text = item.stockAvailable.toString();
      _unitController.text = item.unit;
    });
  }

  void _selectOrder(_ServerOrder order) {
    setState(() {
      _selectedOrderId = order.id;
      _originController.text = order.market;
      _destinationController.text = order.deliveryLocation;
      _produceController.text = order.crop;
      _quantityController.text = order.quantity.toStringAsFixed(
        order.quantity % 1 == 0 ? 0 : 1,
      );
      _unitController.text = order.unit;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_sourceType == 'listing' && _selectedListingId == null) {
      _showError('Select an existing Marketplace listing.');
      return;
    }
    if (_sourceType == 'order' && _selectedOrderId == null) {
      _showError('Select an existing Marketplace order.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
      _result = null;
    });
    try {
      final result = await TransportTrackingService.instance
          .createTransportationRequest(
            sourceType: _sourceType,
            sourceId: _sourceType == 'listing'
                ? _selectedListingId ?? ''
                : _sourceType == 'order'
                ? _selectedOrderId ?? ''
                : '',
            origin: _originController.text.trim(),
            destination: _destinationController.text.trim(),
            produce: _produceController.text.trim(),
            quantity: double.parse(_quantityController.text.trim()),
            unit: _unitController.text.trim(),
          );
      if (!mounted) return;
      setState(() => _result = result);
      if (result.providers.isEmpty) {
        _showError('No eligible provider currently has enough capacity.');
      }
    } catch (error) {
      if (mounted) {
        _showError('Could not create transportation request: $error');
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _book(TransportProviderOption provider) async {
    final result = _result;
    if (result == null) return;
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      await TransportTrackingService.instance.bookTransportationRequest(
        requestId: result.requestId,
        transporterId: provider.id,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Request sent to ${provider.name}. Waiting for confirmation.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) _showError('Could not send the booking request: $error');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showError(String message) {
    setState(() => _error = message);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = context.watch<MarketplaceController>();
    final serverListings = controller.allListings
        .where((item) => item.id.startsWith('lst-'))
        .toList();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Seek Transportation'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Commercial logistics',
            icon: const Icon(Icons.business_center_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const CommercialOperationsScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'What needs transportation?',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Select existing GHarvest information where possible.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'listing', label: Text('Listing')),
                  ButtonSegment(value: 'order', label: Text('Order')),
                  ButtonSegment(value: 'manual', label: Text('Manual')),
                ],
                selected: {_sourceType},
                onSelectionChanged: (value) {
                  setState(() {
                    _sourceType = value.first;
                    _result = null;
                    _error = null;
                  });
                },
              ),
              const SizedBox(height: 20),
              if (_sourceType == 'listing')
                _ListingPicker(
                  listings: serverListings,
                  selectedId: _selectedListingId,
                  onSelected: _selectListing,
                )
              else if (_sourceType == 'order')
                _OrderPicker(
                  orders: _serverOrders,
                  selectedId: _selectedOrderId,
                  isLoading: _isLoadingOrders,
                  onSelected: _selectOrder,
                )
              else
                const _ManualRequestNotice(),
              const SizedBox(height: 18),
              _textField(
                _originController,
                'Pickup location',
                enabled: _sourceType == 'manual',
              ),
              const SizedBox(height: 12),
              _textField(
                _destinationController,
                'Destination',
                enabled: _sourceType == 'manual',
              ),
              const SizedBox(height: 12),
              _textField(
                _produceController,
                'Cargo',
                enabled: _sourceType == 'manual',
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: _textField(
                      _quantityController,
                      'Quantity',
                      enabled: _sourceType == 'manual',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _textField(
                      _unitController,
                      'Unit',
                      enabled: _sourceType == 'manual',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _isSubmitting ? null : _submit,
                icon: const Icon(Icons.search),
                label: Text(
                  _isSubmitting
                      ? 'Checking providers...'
                      : 'Find eligible providers',
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: AppColors.primary,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                _MessageBox(message: _error!, isError: true),
              ],
              if (_result != null) ...[
                const SizedBox(height: 24),
                _RequestSummary(result: _result!),
                const SizedBox(height: 16),
                Text(
                  'Eligible providers',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                if (_result!.providers.isEmpty)
                  const _MessageBox(
                    message: 'No eligible provider has enough capacity.',
                    isError: false,
                  )
                else
                  ..._result!.providers.map(
                    (provider) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _ProviderCard(
                        provider: provider,
                        isBusy: _isSubmitting,
                        onBook: () => _book(provider),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _textField(
    TextEditingController controller,
    String label, {
    bool enabled = true,
    TextInputType? keyboardType,
  }) => TextFormField(
    controller: controller,
    enabled: enabled,
    keyboardType: keyboardType,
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

class _ListingPicker extends StatelessWidget {
  const _ListingPicker({
    required this.listings,
    required this.selectedId,
    required this.onSelected,
  });

  final List<MarketplaceItem> listings;
  final String? selectedId;
  final ValueChanged<MarketplaceItem> onSelected;

  @override
  Widget build(BuildContext context) {
    if (listings.isEmpty) {
      return const _MessageBox(
        message: 'No shared Marketplace listing is available.',
        isError: false,
      );
    }
    return DropdownButtonFormField<String>(
      initialValue: selectedId,
      decoration: const InputDecoration(
        labelText: 'Marketplace listing',
        filled: true,
        border: InputBorder.none,
      ),
      items: listings
          .map(
            (item) => DropdownMenuItem(
              value: item.id,
              child: Text(
                '${item.title} · ${item.stockAvailable} ${item.unit}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
          .toList(),
      onChanged: (id) {
        if (id == null) return;
        onSelected(listings.firstWhere((item) => item.id == id));
      },
    );
  }
}

class _OrderPicker extends StatelessWidget {
  const _OrderPicker({
    required this.orders,
    required this.selectedId,
    required this.isLoading,
    required this.onSelected,
  });

  final List<_ServerOrder> orders;
  final String? selectedId;
  final bool isLoading;
  final ValueChanged<_ServerOrder> onSelected;

  @override
  Widget build(BuildContext context) {
    if (isLoading) return const LinearProgressIndicator();
    if (orders.isEmpty) {
      return const _MessageBox(
        message: 'No shared Marketplace order is available.',
        isError: false,
      );
    }
    return DropdownButtonFormField<String>(
      initialValue: selectedId,
      decoration: const InputDecoration(
        labelText: 'Marketplace order',
        filled: true,
        border: InputBorder.none,
      ),
      items: orders
          .map(
            (order) => DropdownMenuItem(
              value: order.id,
              child: Text(
                '${order.crop} · ${order.quantity} ${order.unit}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
          .toList(),
      onChanged: (id) {
        if (id == null) return;
        onSelected(orders.firstWhere((order) => order.id == id));
      },
    );
  }
}

class _ManualRequestNotice extends StatelessWidget {
  const _ManualRequestNotice();

  @override
  Widget build(BuildContext context) => const _MessageBox(
    message:
        'Use this only when the transportation is not connected to a Marketplace listing or order.',
    isError: false,
  );
}

class _RequestSummary extends StatelessWidget {
  const _RequestSummary({required this.result});

  final TransportRequestResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Transportation request',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text('Pickup: ${result.origin}'),
          Text('Destination: ${result.destination}'),
          Text('Cargo: ${result.quantity} ${result.unit} ${result.produce}'),
        ],
      ),
    );
  }
}

class _ProviderCard extends StatelessWidget {
  const _ProviderCard({
    required this.provider,
    required this.isBusy,
    required this.onBook,
  });

  final TransportProviderOption provider;
  final bool isBusy;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            provider.name,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Capacity ${provider.capacity} ${provider.unit} · '
            '${provider.rating.toStringAsFixed(1)} rating',
          ),
          Text(
            'Estimated GHS ${provider.estimatedCost.toStringAsFixed(2)} · '
            '${provider.etaMinutes} min',
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: isBusy ? null : onBook,
            child: const Text('Request this provider'),
          ),
        ],
      ),
    );
  }
}

class _MessageBox extends StatelessWidget {
  const _MessageBox({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: isError
          ? const Color(0xFFFFF0EE)
          : Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Text(
      message,
      style: TextStyle(color: isError ? const Color(0xFF9D3B34) : null),
    ),
  );
}

class _ServerOrder {
  const _ServerOrder({
    required this.id,
    required this.crop,
    required this.unit,
    required this.market,
    required this.deliveryLocation,
    required this.quantity,
  });

  final String id;
  final String crop;
  final String unit;
  final String market;
  final String deliveryLocation;
  final double quantity;

  factory _ServerOrder.fromJson(Map<String, dynamic> json) => _ServerOrder(
    id: json['id'] as String,
    crop: json['crop'] as String,
    unit: json['unit'] as String,
    market: json['market'] as String,
    deliveryLocation: json['delivery_location'] as String,
    quantity: (json['quantity'] as num).toDouble(),
  );
}

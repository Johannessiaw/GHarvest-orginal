import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/screens/transport/register_transport_screen.dart';
import 'package:gharvest/services/location_service.dart';
import 'package:gharvest/services/map_tile_cache.dart';
import 'package:gharvest/services/transport_tracking_service.dart';
import 'package:latlong2/latlong.dart';

class DriverTrackingScreen extends StatefulWidget {
  const DriverTrackingScreen({super.key});

  @override
  State<DriverTrackingScreen> createState() => _DriverTrackingScreenState();
}

class _DriverTrackingScreenState extends State<DriverTrackingScreen> {
  static const _ghanaCenter = LatLng(7.9465, -1.0232);

  final _trackingService = TransportTrackingService.instance;
  final MapController _mapController = MapController();
  StreamSubscription<LatLng>? _locationSubscription;
  Timer? _heartbeatTimer;
  LatLng? _lastLocation;
  DateTime? _lastSentAt;
  String? _driverId;
  String? _errorMessage;
  String? _status;
  List<TransportJob> _jobs = const [];
  bool _verified = false;
  bool _isOnline = false;
  bool _isLoading = true;
  bool _isBusy = false;
  bool _isLoadingJobs = false;
  bool _isJobBusy = false;
  bool _driverMapReady = false;
  String? _jobError;

  @override
  void initState() {
    super.initState();
    _restoreStatus();
  }

  @override
  void dispose() {
    _locationSubscription?.cancel();
    _heartbeatTimer?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _restoreStatus() async {
    try {
      final driverId = await _trackingService.registeredDriverId;
      if (driverId == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }
      if (mounted) setState(() => _driverId = driverId);
      final status = await _trackingService.getDriverStatus();
      if (!mounted) return;
      setState(() {
        _status = status.status;
        _verified = status.verified;
        _isOnline = status.isOnline;
        _isLoading = false;
      });
      final lastKnownLocation = await LocationService.instance
          .getLastKnownLocation();
      if (mounted && lastKnownLocation != null) {
        setState(() => _lastLocation = lastKnownLocation);
        if (_driverMapReady) _mapController.move(lastKnownLocation, 15);
      }
      if (status.isOnline) await _startSharing();
      if (status.verified) await _loadJobs();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Could not load driver status: $error';
        _isLoading = false;
      });
    }
  }

  Future<void> _toggleOnline() async {
    if (_isOnline) {
      await _stopSharing();
    } else {
      await _startSharing();
    }
  }

  Future<void> _loadJobs() async {
    if (!mounted) return;
    setState(() {
      _isLoadingJobs = true;
      _jobError = null;
    });
    try {
      final jobs = await _trackingService.getMyJobs();
      if (!mounted) return;
      setState(() => _jobs = jobs);
    } catch (error) {
      if (!mounted) return;
      setState(() => _jobError = 'Could not load transportation jobs: $error');
    } finally {
      if (mounted) setState(() => _isLoadingJobs = false);
    }
  }

  Future<void> _acceptJob(TransportJob job) async {
    setState(() {
      _isJobBusy = true;
      _jobError = null;
    });
    try {
      await _trackingService.acceptJob(job.id);
      await _loadJobs();
    } catch (error) {
      if (mounted) {
        setState(() => _jobError = 'Could not accept the job: $error');
      }
    } finally {
      if (mounted) setState(() => _isJobBusy = false);
    }
  }

  Future<void> _declineJob(TransportJob job) async {
    setState(() {
      _isJobBusy = true;
      _jobError = null;
    });
    try {
      await _trackingService.declineJob(job.id);
      await _loadJobs();
    } catch (error) {
      if (mounted) {
        setState(() => _jobError = 'Could not decline the job: $error');
      }
    } finally {
      if (mounted) setState(() => _isJobBusy = false);
    }
  }

  Future<void> _advanceJob(TransportJob job) async {
    final nextStatus = _nextStatus(job.status);
    if (nextStatus == null) return;
    setState(() {
      _isJobBusy = true;
      _jobError = null;
    });
    try {
      await _trackingService.updateJobStatus(job.id, nextStatus);
      await _loadJobs();
    } catch (error) {
      if (mounted) {
        setState(() => _jobError = 'Could not update the job: $error');
      }
    } finally {
      if (mounted) setState(() => _isJobBusy = false);
    }
  }

  String? _nextStatus(String status) => switch (status) {
    'accepted' => 'heading_to_pickup',
    'heading_to_pickup' => 'arrived_at_pickup',
    'arrived_at_pickup' => 'loading',
    'loading' => 'loading_completed',
    'loading_completed' => 'in_transit',
    'in_transit' => 'arrived_at_destination',
    'arrived_at_destination' => 'delivery_confirmed',
    'delivery_confirmed' => 'completed',
    _ => null,
  };

  Future<void> _startSharing() async {
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      final location = await LocationService.instance.getCurrentLocation();
      if (location == null) {
        throw StateError(
          'Location is unavailable. Enable GPS and allow location permission.',
        );
      }
      await _trackingService.updateMyLocation(
        location: location,
        isOnline: true,
      );
      if (!mounted) return;
      setState(() {
        _lastLocation = location;
        _lastSentAt = DateTime.now();
        _isOnline = true;
        _status = 'online';
      });
      if (_driverMapReady) _mapController.move(location, 15);
      _startLocationStream();
      _heartbeatTimer = Timer.periodic(
        const Duration(seconds: 20),
        (_) => _sendLocation(force: true),
      );
    } catch (error) {
      if (mounted) {
        setState(() => _errorMessage = 'Could not go online: $error');
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _startLocationStream() {
    _locationSubscription?.cancel();
    _locationSubscription = LocationService.instance
        .watchCurrentLocation()
        .listen(
          (location) {
            if (!mounted) return;
            setState(() => _lastLocation = location);
            if (_driverMapReady) _mapController.move(location, 15);
            _sendLocation();
          },
          onError: (Object error) {
            if (mounted) {
              setState(
                () => _errorMessage = 'Location updates stopped: $error',
              );
            }
          },
        );
  }

  Future<void> _sendLocation({bool force = false}) async {
    final location = _lastLocation;
    if (!_isOnline || location == null || _isBusy) return;
    final now = DateTime.now();
    if (!force &&
        _lastSentAt != null &&
        now.difference(_lastSentAt!) < const Duration(seconds: 6)) {
      return;
    }
    _isBusy = true;
    try {
      await _trackingService.updateMyLocation(
        location: location,
        isOnline: true,
      );
      _lastSentAt = now;
      if (mounted && _errorMessage != null) {
        setState(() => _errorMessage = null);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _errorMessage = 'Location sharing issue: $error');
      }
    } finally {
      _isBusy = false;
    }
  }

  Future<void> _stopSharing() async {
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    await _locationSubscription?.cancel();
    _locationSubscription = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    try {
      await _trackingService.updateMyLocation(location: null, isOnline: false);
      if (mounted) {
        setState(() {
          _isOnline = false;
          _status = 'offline';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _isOnline = false;
          _status = 'offline';
          _errorMessage =
              'Sharing stopped on this device, but the server did not confirm. '
              'Your last position expires automatically. $error';
        });
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _openRegistration() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const RegisterTransportScreen()),
    );
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
      await _restoreStatus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isPending = _status == 'pending_approval' || !_verified;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Let’s Drive'),
        backgroundColor: theme.colorScheme.primary,
        foregroundColor: theme.colorScheme.onPrimary,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: const [
                        BoxShadow(color: Colors.black12, blurRadius: 16),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 25,
                              backgroundColor:
                                  (_isOnline
                                          ? const Color(0xFF2E9D68)
                                          : theme.colorScheme.onSurfaceVariant)
                                      .withValues(alpha: .12),
                              child: Icon(
                                _isOnline
                                    ? Icons.location_on
                                    : Icons.location_off,
                                color: _isOnline
                                    ? const Color(0xFF2E9D68)
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _isOnline
                                        ? 'You are online'
                                        : isPending
                                        ? 'Approval required'
                                        : 'You are offline',
                                    style: TextStyle(
                                      color: theme.colorScheme.onSurface,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _driverId == null
                                        ? 'Register your transport to begin'
                                        : 'Driver ID: $_driverId',
                                    style: TextStyle(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Text(
                          _isOnline
                              ? 'You are available for suitable transportation jobs.'
                              : isPending
                              ? 'Your transport profile must be reviewed before you can accept jobs.'
                              : 'Go online when you are ready to receive transportation jobs.',
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 18),
                        if (_driverId == null)
                          FilledButton.icon(
                            onPressed: _openRegistration,
                            icon: const Icon(Icons.local_shipping_outlined),
                            label: const Text('Register your transport'),
                            style: _buttonStyle(),
                          )
                        else if (_verified)
                          FilledButton.icon(
                            onPressed: _isBusy ? null : _toggleOnline,
                            icon: Icon(
                              _isOnline
                                  ? Icons.pause_circle
                                  : Icons.play_circle,
                            ),
                            label: Text(
                              _isBusy
                                  ? 'Updating...'
                                  : _isOnline
                                  ? 'Go offline'
                                  : 'Start sharing location',
                            ),
                            style: _buttonStyle(
                              color: _isOnline
                                  ? const Color(0xFF9D3B34)
                                  : theme.colorScheme.primary,
                            ),
                          )
                        else
                          const _PendingApprovalNotice(),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_verified) ...[
                    _buildDriverMap(),
                    const SizedBox(height: 16),
                  ],
                  if (_verified) _buildJobsSection(theme),
                  const SizedBox(height: 16),
                  const _PrivacyNotice(),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF0EE),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(
                          color: Color(0xFF9D3B34),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildDriverMap() => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: SizedBox(
      height: 360,
      child: FlutterMap(
        mapController: _mapController,
        options: MapOptions(
          initialCenter: _lastLocation ?? _ghanaCenter,
          initialZoom: _lastLocation == null ? 6 : 15,
          minZoom: 5,
          maxZoom: 18,
          onMapReady: () {
            _driverMapReady = true;
            final location = _lastLocation;
            if (location != null) _mapController.move(location, 15);
          },
        ),
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.example.gharvest',
            tileProvider: MapTileCache.instance.provider,
            errorTileCallback: (_, _, error) {
              debugPrint('Driver map tile request failed: $error');
            },
          ),
          if (_lastLocation case final location?)
            MarkerLayer(
              markers: [
                Marker(
                  point: location,
                  width: 48,
                  height: 48,
                  child: const Icon(
                    Icons.navigation,
                    color: AppColors.primary,
                    size: 38,
                  ),
                ),
              ],
            ),
          RichAttributionWidget(
            alignment: AttributionAlignment.bottomRight,
            attributions: const [
              TextSourceAttribution('© OpenStreetMap contributors'),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _buildJobsSection(ThemeData theme) {
    final incoming = _jobs
        .where((job) => job.status == 'request_received')
        .toList();
    final activeJobs = _jobs
        .where((job) => job.status != 'request_received')
        .toList();
    final active = activeJobs.isEmpty ? null : activeJobs.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Transportation jobs',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Refresh jobs',
              onPressed: _isLoadingJobs ? null : _loadJobs,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (_isLoadingJobs)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          if (active != null) ...[
            Text(
              'Active job',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            _ActiveJobCard(
              job: active,
              isBusy: _isJobBusy,
              nextAction: _jobActionLabel(active.status),
              onAdvance: () => _advanceJob(active),
            ),
            const SizedBox(height: 16),
          ],
          Text(
            'Incoming requests',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          if (incoming.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                'No incoming transportation requests.',
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
            )
          else
            ...incoming.map(
              (job) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _IncomingJobCard(
                  job: job,
                  isBusy: _isJobBusy,
                  onAccept: () => _acceptJob(job),
                  onDecline: () => _declineJob(job),
                ),
              ),
            ),
        ],
        if (_jobError != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF0EE),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              _jobError!,
              style: const TextStyle(color: Color(0xFF9D3B34), fontSize: 13),
            ),
          ),
        ],
      ],
    );
  }

  String _jobActionLabel(String status) => switch (status) {
    'accepted' => 'Start heading to pickup',
    'heading_to_pickup' => 'Mark arrived at pickup',
    'arrived_at_pickup' => 'Start loading',
    'loading' => 'Complete loading',
    'loading_completed' => 'Start journey',
    'in_transit' => 'Mark arrived at destination',
    'arrived_at_destination' => 'Confirm delivery',
    'delivery_confirmed' => 'Complete job',
    _ => '',
  };

  ButtonStyle _buttonStyle({Color color = AppColors.primary}) =>
      FilledButton.styleFrom(
        backgroundColor: color,
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      );
}

class _IncomingJobCard extends StatelessWidget {
  const _IncomingJobCard({
    required this.job,
    required this.isBusy,
    required this.onAccept,
    required this.onDecline,
  });

  final TransportJob job;
  final bool isBusy;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 12)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'New transportation request',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          _JobDetails(job: job),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: isBusy ? null : onDecline,
                  child: const Text('Decline'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: isBusy ? null : onAccept,
                  child: const Text('Accept'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActiveJobCard extends StatelessWidget {
  const _ActiveJobCard({
    required this.job,
    required this.isBusy,
    required this.nextAction,
    required this.onAdvance,
  });

  final TransportJob job;
  final bool isBusy;
  final String nextAction;
  final VoidCallback onAdvance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 12)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _jobStatusLabel(job.status),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  job.status.replaceAll('_', ' ').toUpperCase(),
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _JobDetails(job: job),
          if (nextAction.isNotEmpty) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: isBusy ? null : onAdvance,
              icon: const Icon(Icons.arrow_forward),
              label: Text(nextAction),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _JobDetails extends StatelessWidget {
  const _JobDetails({required this.job});

  final TransportJob job;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quantity = job.quantity == null
        ? job.cargo
        : '${job.quantity!.toStringAsFixed(job.quantity! % 1 == 0 ? 0 : 1)} '
                  '${job.unit ?? ''} ${job.cargo}'
              .trim();
    final deadline = job.pickupDeadline?.toLocal().toString().split('.').first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _JobDetailRow(
          icon: Icons.trip_origin,
          label: 'Pickup',
          value: job.pickupLocation,
        ),
        const SizedBox(height: 8),
        _JobDetailRow(
          icon: Icons.location_on_outlined,
          label: 'Destination',
          value: job.destination,
        ),
        const SizedBox(height: 8),
        _JobDetailRow(
          icon: Icons.inventory_2_outlined,
          label: 'Cargo',
          value: quantity,
        ),
        if (deadline != null) ...[
          const SizedBox(height: 8),
          _JobDetailRow(
            icon: Icons.schedule,
            label: 'Pickup deadline',
            value: deadline,
          ),
        ],
        if (job.bookingId != null) ...[
          const SizedBox(height: 8),
          Text(
            'Booking: ${job.bookingId}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _JobDetailRow extends StatelessWidget {
  const _JobDetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
              children: [
                TextSpan(
                  text: '$label: ',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                TextSpan(text: value),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

String _jobStatusLabel(String status) => switch (status) {
  'accepted' => 'Job accepted',
  'heading_to_pickup' => 'Heading to pickup',
  'arrived_at_pickup' => 'Arrived at pickup',
  'loading' => 'Loading cargo',
  'loading_completed' => 'Loading completed',
  'in_transit' => 'In transit',
  'arrived_at_destination' => 'Arrived at destination',
  'delivery_confirmed' => 'Delivery confirmed',
  _ => 'Transportation job',
};

class _PendingApprovalNotice extends StatelessWidget {
  const _PendingApprovalNotice();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFFF9F5E9),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        Icon(Icons.hourglass_top, color: AppColors.secondary, size: 20),
        SizedBox(width: 10),
        Expanded(
          child: Text(
            'Your application is awaiting staff approval. Location sharing will unlock once approved.',
            style: TextStyle(
              color: AppColors.secondary,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ),
      ],
    ),
  );
}

class _PrivacyNotice extends StatelessWidget {
  const _PrivacyNotice();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.shield_outlined,
            color: theme.colorScheme.primary,
            size: 20,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Location is shared only while you are online and this screen is open. '
              'You can stop sharing at any time. Stale locations expire automatically.',
              style: TextStyle(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 12,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

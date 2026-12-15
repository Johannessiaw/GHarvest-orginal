import 'dart:async';

import 'package:flutter/material.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/screens/transport/register_transport_screen.dart';
import 'package:gharvest/services/location_service.dart';
import 'package:gharvest/services/transport_tracking_service.dart';
import 'package:latlong2/latlong.dart';

class DriverTrackingScreen extends StatefulWidget {
  const DriverTrackingScreen({super.key});

  @override
  State<DriverTrackingScreen> createState() => _DriverTrackingScreenState();
}

class _DriverTrackingScreenState extends State<DriverTrackingScreen> {
  final _trackingService = TransportTrackingService.instance;
  StreamSubscription<LatLng>? _locationSubscription;
  Timer? _heartbeatTimer;
  LatLng? _lastLocation;
  DateTime? _lastSentAt;
  String? _driverId;
  String? _errorMessage;
  String? _status;
  bool _verified = false;
  bool _isOnline = false;
  bool _isLoading = true;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _restoreStatus();
  }

  @override
  void dispose() {
    _locationSubscription?.cancel();
    _heartbeatTimer?.cancel();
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
      if (status.isOnline) await _startSharing();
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
            _lastLocation = location;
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
    final isPending = _status == 'pending_approval' || !_verified;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Driver location sharing'),
        backgroundColor: AppColors.primary,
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
                      color: Colors.white,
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
                                          : AppColors.muted)
                                      .withValues(alpha: .12),
                              child: Icon(
                                _isOnline
                                    ? Icons.location_on
                                    : Icons.location_off,
                                color: _isOnline
                                    ? const Color(0xFF2E9D68)
                                    : AppColors.muted,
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
                                    style: const TextStyle(
                                      color: AppColors.text,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _driverId == null
                                        ? 'Register your transport to begin'
                                        : 'Driver ID: $_driverId',
                                    style: const TextStyle(
                                      color: AppColors.muted,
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
                              ? 'Your current GPS position is being shared with nearby passengers.'
                              : isPending
                              ? 'Your transport profile must be reviewed before you can share a live location.'
                              : 'Go online when you are ready to share your live GPS position.',
                          style: const TextStyle(
                            color: AppColors.muted,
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
                                  : AppColors.primary,
                            ),
                          )
                        else
                          const _PendingApprovalNotice(),
                      ],
                    ),
                  ),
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

  ButtonStyle _buttonStyle({Color color = AppColors.primary}) =>
      FilledButton.styleFrom(
        backgroundColor: color,
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      );
}

class _PendingApprovalNotice extends StatelessWidget {
  const _PendingApprovalNotice();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFFF9F5E9),
      borderRadius: BorderRadius.circular(14),
    ),
    child: const Row(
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
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.primary.withValues(alpha: .07),
      borderRadius: BorderRadius.circular(16),
    ),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.shield_outlined, color: AppColors.primary, size: 20),
        SizedBox(width: 10),
        Expanded(
          child: Text(
            'Location is shared only while you are online and this screen is open. '
            'You can stop sharing at any time. Stale locations expire automatically.',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              height: 1.45,
            ),
          ),
        ),
      ],
    ),
  );
}

import 'package:geolocator/geolocator.dart';

enum DriverLocationStatus {
  granted,
  denied,
  deniedForever,
  serviceDisabled,
  approximate,
}

class DriverLocationAccess {
  final Future<LocationPermission> Function() _checkPermission;
  final Future<LocationPermission> Function() _requestPermission;
  final Future<bool> Function() _isLocationServiceEnabled;
  final Future<LocationAccuracyStatus> Function() _getLocationAccuracy;
  final Future<bool> Function() _openAppSettings;
  final Future<bool> Function() _openLocationSettings;

  DriverLocationAccess({
    Future<LocationPermission> Function()? checkPermission,
    Future<LocationPermission> Function()? requestPermission,
    Future<bool> Function()? isLocationServiceEnabled,
    Future<LocationAccuracyStatus> Function()? getLocationAccuracy,
    Future<bool> Function()? openAppSettings,
    Future<bool> Function()? openLocationSettings,
  }) : _checkPermission = checkPermission ?? Geolocator.checkPermission,
       _requestPermission = requestPermission ?? Geolocator.requestPermission,
       _isLocationServiceEnabled =
           isLocationServiceEnabled ?? Geolocator.isLocationServiceEnabled,
       _getLocationAccuracy =
           getLocationAccuracy ?? Geolocator.getLocationAccuracy,
       _openAppSettings = openAppSettings ?? Geolocator.openAppSettings,
       _openLocationSettings =
           openLocationSettings ?? Geolocator.openLocationSettings;

  Future<DriverLocationStatus> request() async {
    var permission = await _checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await _requestPermission();
    }
    return _status(permission);
  }

  Future<DriverLocationStatus> check() async =>
      _status(await _checkPermission());

  Future<bool> openAppSettings() => _openAppSettings();

  Future<bool> openLocationSettings() => _openLocationSettings();

  Future<DriverLocationStatus> _status(LocationPermission permission) async {
    if (permission == LocationPermission.deniedForever) {
      return DriverLocationStatus.deniedForever;
    }
    if (permission != LocationPermission.always &&
        permission != LocationPermission.whileInUse) {
      return DriverLocationStatus.denied;
    }
    if (!await _isLocationServiceEnabled()) {
      return DriverLocationStatus.serviceDisabled;
    }
    if (await _getLocationAccuracy() == LocationAccuracyStatus.reduced) {
      return DriverLocationStatus.approximate;
    }
    return DriverLocationStatus.granted;
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:school_bus_client/services/driver_location_access.dart';

void main() {
  test('requests permission on driver entry and requires precise GPS', () async {
    var permissionRequested = false;
    final access = DriverLocationAccess(
      checkPermission: () async => LocationPermission.denied,
      requestPermission: () async {
        permissionRequested = true;
        return LocationPermission.whileInUse;
      },
      isLocationServiceEnabled: () async => true,
      getLocationAccuracy: () async => LocationAccuracyStatus.precise,
    );

    expect(await access.request(), DriverLocationStatus.granted);
    expect(permissionRequested, isTrue);
  });

  test('does not accept approximate location for driver navigation', () async {
    final access = DriverLocationAccess(
      checkPermission: () async => LocationPermission.whileInUse,
      isLocationServiceEnabled: () async => true,
      getLocationAccuracy: () async => LocationAccuracyStatus.reduced,
    );

    expect(await access.request(), DriverLocationStatus.approximate);
  });

  test('reports disabled location services and permanent denial', () async {
    final disabled = DriverLocationAccess(
      checkPermission: () async => LocationPermission.whileInUse,
      isLocationServiceEnabled: () async => false,
    );
    final denied = DriverLocationAccess(
      checkPermission: () async => LocationPermission.deniedForever,
    );

    expect(await disabled.request(), DriverLocationStatus.serviceDisabled);
    expect(await denied.request(), DriverLocationStatus.deniedForever);
  });
}

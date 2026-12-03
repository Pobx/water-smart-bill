/// Returns the runtime Android permission names required for Bluetooth printer
/// discovery and connection on the given [sdkInt].
///
/// - Android 10–11 (API 29–30): `ACCESS_FINE_LOCATION`
/// - Android 12+ (API 31+): `BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT`
List<String> requiredBluetoothPermissionsForAndroidSdk(int sdkInt) {
  if (sdkInt >= 31) {
    return const ['BLUETOOTH_SCAN', 'BLUETOOTH_CONNECT'];
  }
  return const ['ACCESS_FINE_LOCATION'];
}

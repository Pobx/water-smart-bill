package th.go.watersmartbill.app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.BluetoothSocket
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.io.OutputStream
import java.util.UUID
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * Native Android MethodChannel bridge for Bluetooth Classic SPP (RFCOMM) and
 * BLE GATT thermal receipt printers (58mm / 80mm ESC/POS).
 *
 * Security (evidence-hygiene): Never logs ESC/POS payloads or citizen PII.
 */
class BluetoothPrinterChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "th.go.watersmartbill/bluetooth_printer"
        const val PERMISSION_REQUEST_CODE = 42081
        private val SPP_UUID: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
        private const val SPP_CHUNK_SIZE = 512
        private const val SPP_CHUNK_DELAY_MS = 10L
        private const val BLE_SCAN_WINDOW_MS = 2200L
        private const val BLE_CHUNK_DELAY_MS = 15L
    }

    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()

    private var pendingPermissionResult: MethodChannel.Result? = null

    // Active SPP connection
    @Volatile
    private var sppSocket: BluetoothSocket? = null

    @Volatile
    private var sppOutput: OutputStream? = null

    // Active BLE connection
    @Volatile
    private var bleGatt: BluetoothGatt? = null

    @Volatile
    private var bleWriteCharacteristic: BluetoothGattCharacteristic? = null

    @Volatile
    private var bleMtu: Int = 23

    @Volatile
    private var activeTransport: String? = null

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        ioExecutor.execute {
            closeActiveConnections()
        }
        ioExecutor.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "ensurePermissions" -> handleEnsurePermissions(result)
            "scanDevices" -> handleScanDevices(result)
            "connect" -> {
                val address = call.argument<String>("address")?.trim().orEmpty()
                val transport = call.argument<String>("transport")?.lowercase() ?: "spp"
                if (address.isEmpty()) {
                    result.error("INVALID_ARGS", "Missing printer Bluetooth address", null)
                    return
                }
                handleConnect(address, transport, result)
            }
            "write" -> {
                val bytes = call.argument<ByteArray>("bytes")
                if (bytes == null) {
                    result.error("INVALID_ARGS", "Missing ESC/POS byte payload", null)
                    return
                }
                handleWrite(bytes, result)
            }
            "disconnect" -> {
                ioExecutor.execute {
                    closeActiveConnections()
                    postSuccess(result, true)
                }
            }
            "getAppVersion" -> {
                try {
                    val pkgInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        activity.packageManager.getPackageInfo(
                            activity.packageName,
                            PackageManager.PackageInfoFlags.of(0),
                        )
                    } else {
                        @Suppress("DEPRECATION")
                        activity.packageManager.getPackageInfo(activity.packageName, 0)
                    }
                    val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        pkgInfo.longVersionCode
                    } else {
                        @Suppress("DEPRECATION")
                        pkgInfo.versionCode.toLong()
                    }
                    result.success(
                        hashMapOf(
                            "version" to (pkgInfo.versionName ?: "1.1.0"),
                            "buildNumber" to versionCode.toString(),
                        ),
                    )
                } catch (e: Throwable) {
                    result.error("VERSION_ERROR", e.message ?: "Unable to read app version", null)
                }
            }
            else -> result.notImplemented()
        }
    }

    fun onRequestPermissionsResult(
        requestCode: Int,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != PERMISSION_REQUEST_CODE) {
            return false
        }
        val pending = pendingPermissionResult ?: return true
        pendingPermissionResult = null

        val allGranted = grantResults.isNotEmpty() &&
            grantResults.all { it == PackageManager.PERMISSION_GRANTED }
        if (allGranted) {
            pending.success(true)
        } else {
            pending.error(
                "PERMISSION_DENIED",
                "Bluetooth permissions were not granted",
                null,
            )
        }
        return true
    }

    private fun requiredPermissions(): Array<String> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(
                Manifest.permission.BLUETOOTH_SCAN,
                Manifest.permission.BLUETOOTH_CONNECT,
            )
        } else {
            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }
    }

    private fun hasAllRequiredPermissions(): Boolean {
        return requiredPermissions().all { perm ->
            ContextCompat.checkSelfPermission(activity, perm) == PackageManager.PERMISSION_GRANTED
        }
    }

    private fun handleEnsurePermissions(result: MethodChannel.Result) {
        if (hasAllRequiredPermissions()) {
            result.success(true)
            return
        }
        if (pendingPermissionResult != null) {
            result.error("PERMISSION_IN_PROGRESS", "Permission request already in progress", null)
            return
        }
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(
            activity,
            requiredPermissions(),
            PERMISSION_REQUEST_CODE,
        )
    }

    private fun getBluetoothAdapter(): BluetoothAdapter? {
        val manager = activity.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        return manager?.adapter
    }

    @SuppressLint("MissingPermission")
    private fun handleScanDevices(result: MethodChannel.Result) {
        if (!hasAllRequiredPermissions()) {
            result.error("PERMISSION_DENIED", "Bluetooth permissions are required", null)
            return
        }
        val adapter = getBluetoothAdapter()
        if (adapter == null) {
            result.error("BLUETOOTH_UNAVAILABLE", "Device does not support Bluetooth", null)
            return
        }
        if (!adapter.isEnabled) {
            result.error("BLUETOOTH_OFF", "Bluetooth is turned off", null)
            return
        }

        ioExecutor.execute {
            try {
                val found = LinkedHashMap<String, MutableMap<String, Any?>>()

                // 1. Collect all paired (bonded) devices first — Android Classic SPP
                //    thermal printers (58mm/80mm) appear here immediately.
                val bonded = adapter.bondedDevices.orEmpty()
                for (device in bonded) {
                    val address = device.address ?: continue
                    val name = device.name?.trim().takeUnless { it.isNullOrEmpty() } ?: address
                    val transport = if (device.type == BluetoothDevice.DEVICE_TYPE_LE) "ble" else "spp"
                    found[address] = hashMapOf(
                        "id" to address,
                        "name" to name,
                        "address" to address,
                        "transport" to transport,
                        "bonded" to true,
                    )
                }

                // 2. Quick BLE scan window to discover unpaired BLE-only printers.
                val bleScanner = adapter.bluetoothLeScanner
                if (bleScanner != null) {
                    val bleCallback = object : ScanCallback() {
                        override fun onScanResult(callbackType: Int, scanResult: ScanResult) {
                            val dev = scanResult.device ?: return
                            val addr = dev.address ?: return
                            val rawName = scanResult.scanRecord?.deviceName ?: dev.name
                            val name = rawName?.trim()
                            if (name.isNullOrEmpty()) return
                            synchronized(found) {
                                if (!found.containsKey(addr)) {
                                    found[addr] = hashMapOf(
                                        "id" to addr,
                                        "name" to name,
                                        "address" to addr,
                                        "transport" to "ble",
                                        "rssi" to scanResult.rssi,
                                        "bonded" to false,
                                    )
                                }
                            }
                        }
                    }
                    try {
                        bleScanner.startScan(bleCallback)
                        Thread.sleep(BLE_SCAN_WINDOW_MS)
                    } catch (_: Throwable) {
                        // Ignore BLE scan issues; bonded Classic SPP list still succeeds.
                    } finally {
                        try {
                            bleScanner.stopScan(bleCallback)
                        } catch (_: Throwable) {
                            // Ignore stop failures.
                        }
                    }
                }

                val sorted = synchronized(found) {
                    found.values.sortedWith(
                        compareByDescending<Map<String, Any?>> { isLikelyThermalPrinter(it["name"] as? String ?: "") }
                            .thenByDescending { (it["bonded"] as? Boolean) == true }
                            .thenBy { (it["name"] as? String ?: "").lowercase() },
                    )
                }
                postSuccess(result, sorted)
            } catch (sec: SecurityException) {
                postError(result, "PERMISSION_DENIED", sec.message ?: "Bluetooth permission denied")
            } catch (e: Throwable) {
                postError(result, "SCAN_FAILED", e.message ?: "Bluetooth scan failed")
            }
        }
    }

    private fun isLikelyThermalPrinter(name: String): Boolean {
        val lower = name.lowercase()
        return lower.contains("print") ||
            lower.contains("pos") ||
            lower.contains("mpt") ||
            lower.contains("mtp") ||
            lower.contains("xp-") ||
            lower.contains("xprinter") ||
            lower.contains("rpp") ||
            lower.contains("gp-") ||
            lower.contains("gprinter") ||
            lower.contains("sunmi") ||
            lower.contains("thermal") ||
            lower.contains("bt-58") ||
            lower.contains("bt58") ||
            lower.contains("pt-210") ||
            lower.contains("58mm") ||
            lower.contains("80mm")
    }

    @SuppressLint("MissingPermission")
    private fun handleConnect(address: String, transport: String, result: MethodChannel.Result) {
        if (!hasAllRequiredPermissions()) {
            result.error("PERMISSION_DENIED", "Bluetooth permissions are required", null)
            return
        }
        val adapter = getBluetoothAdapter()
        if (adapter == null) {
            result.error("BLUETOOTH_UNAVAILABLE", "Device does not support Bluetooth", null)
            return
        }
        if (!adapter.isEnabled) {
            result.error("BLUETOOTH_OFF", "Bluetooth is turned off", null)
            return
        }

        ioExecutor.execute {
            closeActiveConnections()
            try {
                val device = adapter.getRemoteDevice(address)
                if (transport == "ble") {
                    connectBle(device)
                } else {
                    connectSpp(adapter, device)
                }
                postSuccess(result, true)
            } catch (sec: SecurityException) {
                closeActiveConnections()
                postError(result, "PERMISSION_DENIED", sec.message ?: "Bluetooth permission denied")
            } catch (e: Throwable) {
                closeActiveConnections()
                postError(result, "CONNECT_FAILED", e.message ?: "Unable to connect to printer")
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun connectSpp(adapter: BluetoothAdapter, device: BluetoothDevice) {
        try {
            if (adapter.isDiscovering) {
                adapter.cancelDiscovery()
            }
        } catch (_: Throwable) {
            // Best-effort discovery cancellation.
        }

        val socket = tryOpenSppSocket(device)
        sppSocket = socket
        sppOutput = socket.outputStream
        activeTransport = "spp"
    }

    @SuppressLint("MissingPermission")
    private fun tryOpenSppSocket(device: BluetoothDevice): BluetoothSocket {
        // 1. Standard secure RFCOMM SPP socket
        try {
            val secure = device.createRfcommSocketToServiceRecord(SPP_UUID)
            secure.connect()
            return secure
        } catch (_: IOException) {
            // Fall through to insecure RFCOMM (required by many 58mm POS printers).
        }

        // 2. Insecure RFCOMM SPP socket
        try {
            val insecure = device.createInsecureRfcommSocketToServiceRecord(SPP_UUID)
            insecure.connect()
            return insecure
        } catch (_: IOException) {
            // Fall through to RFCOMM channel 1 reflection fallback.
        }

        // 3. Channel-1 fallback for non-standard SDP records
        val method = device.javaClass.getMethod("createRfcommSocket", Int::class.javaPrimitiveType)
        val fallback = method.invoke(device, 1) as BluetoothSocket
        fallback.connect()
        return fallback
    }

    @SuppressLint("MissingPermission")
    private fun connectBle(device: BluetoothDevice) {
        val latch = CountDownLatch(1)
        var connectError: String? = null

        val callback = object : BluetoothGattCallback() {
            override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
                if (status != BluetoothGatt.GATT_SUCCESS) {
                    connectError = "BLE connection error (status=$status)"
                    latch.countDown()
                    return
                }
                if (newState == BluetoothProfile.STATE_CONNECTED) {
                    bleGatt = gatt
                    gatt.requestMtu(185)
                    gatt.discoverServices()
                } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                    if (activeTransport == "ble") {
                        closeActiveConnections()
                    }
                    latch.countDown()
                }
            }

            override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) {
                if (status == BluetoothGatt.GATT_SUCCESS && mtu >= 23) {
                    bleMtu = mtu
                }
            }

            override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
                if (status != BluetoothGatt.GATT_SUCCESS) {
                    connectError = "BLE service discovery failed (status=$status)"
                    latch.countDown()
                    return
                }
                var candidate: BluetoothGattCharacteristic? = null
                for (service in gatt.services) {
                    for (ch in service.characteristics) {
                        val props = ch.properties
                        val writable = (props and BluetoothGattCharacteristic.PROPERTY_WRITE) != 0 ||
                            (props and BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE) != 0
                        if (writable) {
                            candidate = ch
                            break
                        }
                    }
                    if (candidate != null) break
                }
                if (candidate == null) {
                    connectError = "No writable BLE printer characteristic found"
                } else {
                    bleWriteCharacteristic = candidate
                    activeTransport = "ble"
                }
                latch.countDown()
            }
        }

        val gatt = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            device.connectGatt(activity, false, callback, BluetoothDevice.TRANSPORT_LE)
        } else {
            device.connectGatt(activity, false, callback)
        }
        bleGatt = gatt

        val completed = latch.await(10, TimeUnit.SECONDS)
        if (!completed) {
            throw IOException("BLE connection timed out")
        }
        if (connectError != null || bleWriteCharacteristic == null) {
            throw IOException(connectError ?: "BLE printer connection failed")
        }
    }

    @SuppressLint("MissingPermission")
    private fun handleWrite(bytes: ByteArray, result: MethodChannel.Result) {
        ioExecutor.execute {
            try {
                when (activeTransport) {
                    "spp" -> {
                        val out = sppOutput ?: throw IOException("SPP printer is not connected")
                        var offset = 0
                        while (offset < bytes.size) {
                            val end = minOf(offset + SPP_CHUNK_SIZE, bytes.size)
                            out.write(bytes, offset, end - offset)
                            out.flush()
                            offset = end
                            if (offset < bytes.size) {
                                Thread.sleep(SPP_CHUNK_DELAY_MS)
                            }
                        }
                    }
                    "ble" -> {
                        val gatt = bleGatt ?: throw IOException("BLE printer is not connected")
                        val ch = bleWriteCharacteristic ?: throw IOException("BLE characteristic unavailable")
                        val chunkSize = maxOf(20, bleMtu - 3)
                        val writeType =
                            if ((ch.properties and BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE) != 0) {
                                BluetoothGattCharacteristic.WRITE_TYPE_NO_RESPONSE
                            } else {
                                BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
                            }
                        var offset = 0
                        while (offset < bytes.size) {
                            val end = minOf(offset + chunkSize, bytes.size)
                            val chunk = bytes.copyOfRange(offset, end)
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                gatt.writeCharacteristic(ch, chunk, writeType)
                            } else {
                                @Suppress("DEPRECATION")
                                ch.writeType = writeType
                                @Suppress("DEPRECATION")
                                ch.value = chunk
                                @Suppress("DEPRECATION")
                                gatt.writeCharacteristic(ch)
                            }
                            offset = end
                            if (offset < bytes.size) {
                                Thread.sleep(BLE_CHUNK_DELAY_MS)
                            }
                        }
                    }
                    else -> throw IOException("No active Bluetooth printer connection")
                }
                postSuccess(result, true)
            } catch (e: Throwable) {
                closeActiveConnections()
                postError(result, "WRITE_FAILED", e.message ?: "Failed to send print data")
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun closeActiveConnections() {
        activeTransport = null
        try {
            sppOutput?.close()
        } catch (_: Throwable) {
        }
        sppOutput = null
        try {
            sppSocket?.close()
        } catch (_: Throwable) {
        }
        sppSocket = null
        try {
            bleGatt?.disconnect()
            bleGatt?.close()
        } catch (_: Throwable) {
        }
        bleGatt = null
        bleWriteCharacteristic = null
        bleMtu = 23
    }

    private fun postSuccess(result: MethodChannel.Result, value: Any?) {
        mainHandler.post { result.success(value) }
    }

    private fun postError(result: MethodChannel.Result, code: String, message: String) {
        mainHandler.post { result.error(code, message, null) }
    }
}

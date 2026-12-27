package com.albumcapdoi.poc.nearby_book

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.Application
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothGattServer
import android.bluetooth.BluetoothGattServerCallback
import android.bluetooth.BluetoothGattService
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.bluetooth.le.BluetoothLeAdvertiser
import android.bluetooth.le.BluetoothLeScanner
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.io.ByteArrayOutputStream
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * Pure Kotlin chunker/reassembler for GATT packets so messages > 20 bytes
 * transmit cleanly across devices regardless of negotiated ATT MTU.
 *
 * Frame layout: [MAGIC=0xAB, msgId, totalChunks, chunkIndex, payload...]
 */
internal class GattPacketFramer(
    private val maxPayloadSize: Int = 2048,
) {
    private var nextMsgId: Int = 1
    private var activeMsgId: Int = -1
    private var expectedChunks: Int = 0
    private val receivedChunks = HashMap<Int, ByteArray>()

    @Synchronized
    fun encode(payload: ByteArray, mtu: Int): List<ByteArray> {
        if (payload.isEmpty() || payload.size > maxPayloadSize) {
            return emptyList()
        }
        val usableChunk = max(16, min(mtu - 7, 180))
        val total = (payload.size + usableChunk - 1) / usableChunk
        if (total > 250) return emptyList()

        val msgId = nextMsgId and 0xFF
        nextMsgId = (nextMsgId + 1) and 0xFF
        if (nextMsgId == 0) nextMsgId = 1

        val frames = ArrayList<ByteArray>(total)
        for (idx in 0 until total) {
            val start = idx * usableChunk
            val end = min(start + usableChunk, payload.size)
            val sliceLen = end - start
            val frame = ByteArray(4 + sliceLen)
            frame[0] = MAGIC
            frame[1] = msgId.toByte()
            frame[2] = total.toByte()
            frame[3] = idx.toByte()
            System.arraycopy(payload, start, frame, 4, sliceLen)
            frames.add(frame)
        }
        return frames
    }

    @Synchronized
    fun decodeFrame(frame: ByteArray): ByteArray? {
        if (frame.size < 5 || frame[0] != MAGIC) return null
        val msgId = frame[1].toInt() and 0xFF
        val total = frame[2].toInt() and 0xFF
        val idx = frame[3].toInt() and 0xFF
        if (total <= 0 || total > 250 || idx < 0 || idx >= total) return null

        if (msgId != activeMsgId) {
            activeMsgId = msgId
            expectedChunks = total
            receivedChunks.clear()
        } else if (total != expectedChunks) {
            reset()
            return null
        }

        val chunkData = frame.copyOfRange(4, frame.size)
        receivedChunks[idx] = chunkData

        if (receivedChunks.size == expectedChunks) {
            val out = ByteArrayOutputStream()
            for (i in 0 until expectedChunks) {
                val part = receivedChunks[i] ?: run {
                    reset()
                    return null
                }
                out.write(part)
                if (out.size() > maxPayloadSize) {
                    reset()
                    return null
                }
            }
            reset()
            return out.toByteArray()
        }
        return null
    }

    @Synchronized
    fun reset() {
        activeMsgId = -1
        expectedChunks = 0
        receivedChunks.clear()
    }

    companion object {
        const val MAGIC: Byte = 0xAB.toByte()
    }
}

/**
 * Foreground-only Android BLE (Central/Peripheral GATT) + Motion sensor bridge.
 *
 * Security & privacy invariants (V1.1):
 * - Advertises ONLY the 128-bit Service UUID (no device name, no user ID, no secrets).
 * - Requests Android version-appropriate BLE permissions ONLY when explicitly asked by Dart.
 * - Immediately stops BLE scanning/advertising/GATT and unregisters sensors on Activity pause/background.
 * - Never auto-restarts discovery or sensors without fresh user consent.
 */
class NearbyBookPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    ActivityAware,
    PluginRegistry.RequestPermissionsResultListener,
    Application.ActivityLifecycleCallbacks,
    SensorEventListener {

    private lateinit var appContext: Context
    private lateinit var methodChannel: MethodChannel
    private lateinit var bleEventChannel: EventChannel
    private lateinit var motionEventChannel: EventChannel

    private val mainHandler = Handler(Looper.getMainLooper())
    private var activity: Activity? = null
    private var activityBinding: ActivityPluginBinding? = null
    private var application: Application? = null

    @Volatile
    private var bleEventSink: EventChannel.EventSink? = null

    @Volatile
    private var motionEventSink: EventChannel.EventSink? = null

    private var pendingPermissionResult: MethodChannel.Result? = null

    // BLE state
    private var bluetoothManager: BluetoothManager? = null
    private var bluetoothAdapter: BluetoothAdapter? = null
    private var bleScanner: BluetoothLeScanner? = null
    private var bleAdvertiser: BluetoothLeAdvertiser? = null

    private var activeServiceUuid: UUID? = null
    private var activeCharUuid: UUID? = null
    private var activeRole: String? = null
    private var negotiatedMtu: Int = 23

    private var scanCallback: ScanCallback? = null
    private var advertiseCallback: AdvertiseCallback? = null
    private var gattClient: BluetoothGatt? = null
    private var clientChar: BluetoothGattCharacteristic? = null

    private var gattServer: BluetoothGattServer? = null
    private var serverChar: BluetoothGattCharacteristic? = null
    private var connectedCentralDevice: BluetoothDevice? = null
    private var centralCccdSubscribed: Boolean = false

    // Opaque ephemeral handles so raw Bluetooth MAC addresses are never exposed to logs/UI
    private val discoveredDevices = ConcurrentHashMap<String, BluetoothDevice>()
    private val addressToHandle = ConcurrentHashMap<String, String>()
    private var nextHandleSeq = 1

    private val packetFramer = GattPacketFramer()
    private val txQueue = ArrayDeque<ByteArray>()
    private var txInFlight = false

    // Sensor state
    private var sensorManager: SensorManager? = null
    private var sensorsActive = false
    private var hasRotationVector = false
    private var hasGyroscope = false
    private val latestQuat = FloatArray(4) { if (it == 3) 1f else 0f }
    private val latestGyro = FloatArray(3)
    private val latestAccel = FloatArray(3)
    private var lastMotionEmitMs: Long = 0L

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        appContext = binding.applicationContext
        bluetoothManager = appContext.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        bluetoothAdapter = bluetoothManager?.adapter
        sensorManager = appContext.getSystemService(Context.SENSOR_SERVICE) as? SensorManager

        methodChannel = MethodChannel(binding.binaryMessenger, METHOD_CHANNEL)
        methodChannel.setMethodCallHandler(this)

        bleEventChannel = EventChannel(binding.binaryMessenger, BLE_EVENT_CHANNEL)
        bleEventChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                bleEventSink = events
            }

            override fun onCancel(arguments: Any?) {
                bleEventSink = null
            }
        })

        motionEventChannel = EventChannel(binding.binaryMessenger, MOTION_EVENT_CHANNEL)
        motionEventChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                motionEventSink = events
            }

            override fun onCancel(arguments: Any?) {
                motionEventSink = null
                stopMotionSensorsInternal()
            }
        })
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        stopAllInternal("engine_detached")
        methodChannel.setMethodCallHandler(null)
        bleEventChannel.setStreamHandler(null)
        motionEventChannel.setStreamHandler(null)
        bleEventSink = null
        motionEventSink = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
        application = binding.activity.application
        application?.registerActivityLifecycleCallbacks(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        detachActivityListeners()
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        onAttachedToActivity(binding)
    }

    override fun onDetachedFromActivity() {
        stopAllInternal("activity_detached")
        detachActivityListeners()
    }

    private fun detachActivityListeners() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        application?.unregisterActivityLifecycleCallbacks(this)
        activityBinding = null
        activity = null
        application = null
    }

    // --- ActivityLifecycleCallbacks: foreground-only guarantee ---

    override fun onActivityPaused(act: Activity) {
        if (act === activity) {
            stopAllInternal("app_backgrounded")
        }
    }

    override fun onActivityCreated(act: Activity, savedInstanceState: Bundle?) {}
    override fun onActivityStarted(act: Activity) {}
    override fun onActivityResumed(act: Activity) {}
    override fun onActivityStopped(act: Activity) {
        if (act === activity) {
            stopAllInternal("app_stopped")
        }
    }
    override fun onActivitySaveInstanceState(act: Activity, outState: Bundle) {}
    override fun onActivityDestroyed(act: Activity) {
        if (act === activity) {
            stopAllInternal("activity_destroyed")
        }
    }

    // --- MethodChannel dispatch ---

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "checkCapabilities" -> result.success(buildCapabilityMap())
            "requestBlePermissions" -> handleRequestBlePermissions(result)
            "startAdvertising" -> {
                val serviceUuid = call.argument<String>("serviceUuid")
                val charUuid = call.argument<String>("charUuid")
                if (serviceUuid.isNullOrBlank() || charUuid.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "serviceUuid and charUuid are required", null)
                    return
                }
                result.success(startAdvertisingInternal(serviceUuid, charUuid))
            }
            "startScanning" -> {
                val serviceUuid = call.argument<String>("serviceUuid")
                val charUuid = call.argument<String>("charUuid")
                if (serviceUuid.isNullOrBlank() || charUuid.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "serviceUuid and charUuid are required", null)
                    return
                }
                result.success(startScanningInternal(serviceUuid, charUuid))
            }
            "connectToPeer" -> {
                val peerHandle = call.argument<String>("peerHandle")
                val serviceUuid = call.argument<String>("serviceUuid")
                val charUuid = call.argument<String>("charUuid")
                if (peerHandle.isNullOrBlank() || serviceUuid.isNullOrBlank() || charUuid.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "peerHandle, serviceUuid and charUuid are required", null)
                    return
                }
                result.success(connectToPeerInternal(peerHandle, serviceUuid, charUuid))
            }
            "sendPacket" -> {
                val payload = call.argument<ByteArray>("payload")
                if (payload == null || payload.isEmpty()) {
                    result.success(false)
                    return
                }
                result.success(enqueuePacket(payload))
            }
            "requestRssi" -> result.success(requestRssiInternal())
            "stopBle" -> {
                stopBleInternal("stopped_by_user")
                result.success(null)
            }
            "startMotionSensors" -> {
                val periodUs = call.argument<Int>("samplingPeriodUs") ?: 20000
                result.success(startMotionSensorsInternal(periodUs))
            }
            "stopMotionSensors" -> {
                stopMotionSensorsInternal()
                result.success(null)
            }
            "stopAll" -> {
                stopAllInternal("stopped_by_user")
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    // --- Capabilities & Android version-aware permissions ---

    private fun requiredBlePermissions(): List<String> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            listOf(
                Manifest.permission.BLUETOOTH_SCAN,
                Manifest.permission.BLUETOOTH_ADVERTISE,
                Manifest.permission.BLUETOOTH_CONNECT,
            )
        } else {
            listOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }
    }

    private fun missingBlePermissions(): List<String> {
        return requiredBlePermissions().filter { perm ->
            appContext.checkSelfPermission(perm) != PackageManager.PERMISSION_GRANTED
        }
    }

    private fun buildCapabilityMap(): Map<String, Any> {
        val adapter = bluetoothAdapter
        val bleFeature = appContext.packageManager.hasSystemFeature(PackageManager.FEATURE_BLUETOOTH_LE)
        val missing = missingBlePermissions()
        val granted = missing.isEmpty()
        val btEnabled = adapter?.isEnabled == true
        val canAdvertise = try {
            bleFeature && btEnabled && (adapter?.isMultipleAdvertisementSupported == true) &&
                (adapter?.bluetoothLeAdvertiser != null)
        } catch (_: SecurityException) {
            false
        }
        val canScan = try {
            bleFeature && btEnabled && (adapter?.bluetoothLeScanner != null)
        } catch (_: SecurityException) {
            false
        }
        return mapOf(
            "bluetoothSupported" to (adapter != null),
            "bluetoothEnabled" to btEnabled,
            "bleSupported" to bleFeature,
            "canScan" to canScan,
            "canAdvertise" to canAdvertise,
            "androidSdkInt" to Build.VERSION.SDK_INT,
            "permissionGranted" to granted,
            "missingPermissions" to missing,
        )
    }

    private fun handleRequestBlePermissions(result: MethodChannel.Result) {
        val missing = missingBlePermissions()
        if (missing.isEmpty()) {
            result.success(buildCapabilityMap())
            return
        }
        val act = activity
        if (act == null) {
            result.success(buildCapabilityMap())
            return
        }
        if (pendingPermissionResult != null) {
            result.error("PERMISSION_IN_PROGRESS", "Permission request already in flight", null)
            return
        }
        pendingPermissionResult = result
        act.requestPermissions(missing.toTypedArray(), REQUEST_CODE_BLE_PERMISSIONS)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_CODE_BLE_PERMISSIONS) return false
        val pending = pendingPermissionResult
        pendingPermissionResult = null
        mainHandler.post {
            pending?.success(buildCapabilityMap())
        }
        return true
    }

    // --- BLE Peripheral (Advertise + GATT Server) ---

    @SuppressLint("MissingPermission")
    private fun startAdvertisingInternal(serviceUuidStr: String, charUuidStr: String): Boolean {
        stopBleInternal("restarting_peripheral")
        if (missingBlePermissions().isNotEmpty()) {
            emitBleError("PERMISSION_DENIED", "Missing Bluetooth permissions")
            return false
        }
        val adapter = bluetoothAdapter
        if (adapter == null || !adapter.isEnabled) {
            emitBleError("BLUETOOTH_DISABLED", "Bluetooth is unavailable or disabled")
            return false
        }
        if (!adapter.isMultipleAdvertisementSupported) {
            emitBleError("ADVERTISE_UNSUPPORTED", "Device does not support BLE advertising")
            return false
        }
        val advertiser = adapter.bluetoothLeAdvertiser
        if (advertiser == null) {
            emitBleError("ADVERTISE_UNSUPPORTED", "BluetoothLeAdvertiser unavailable")
            return false
        }

        val serviceUuid = runCatching { UUID.fromString(serviceUuidStr) }.getOrNull() ?: return false
        val charUuid = runCatching { UUID.fromString(charUuidStr) }.getOrNull() ?: return false
        activeServiceUuid = serviceUuid
        activeCharUuid = charUuid
        activeRole = "peripheral"
        negotiatedMtu = 23

        val server = bluetoothManager?.openGattServer(appContext, gattServerCallback)
        if (server == null) {
            emitBleError("GATT_SERVER_FAILED", "Unable to open GATT server")
            return false
        }
        gattServer = server

        val service = BluetoothGattService(serviceUuid, BluetoothGattService.SERVICE_TYPE_PRIMARY)
        val characteristic = BluetoothGattCharacteristic(
            charUuid,
            BluetoothGattCharacteristic.PROPERTY_WRITE or
                BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE or
                BluetoothGattCharacteristic.PROPERTY_NOTIFY or
                BluetoothGattCharacteristic.PROPERTY_READ,
            BluetoothGattCharacteristic.PERMISSION_WRITE or
                BluetoothGattCharacteristic.PERMISSION_READ,
        )
        val cccd = BluetoothGattDescriptor(
            CCCD_UUID,
            BluetoothGattDescriptor.PERMISSION_READ or BluetoothGattDescriptor.PERMISSION_WRITE,
        )
        characteristic.addDescriptor(cccd)
        service.addCharacteristic(characteristic)
        serverChar = characteristic
        server.addService(service)

        val settings = AdvertiseSettings.Builder()
            .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
            .setConnectable(true)
            .setTimeout(0)
            .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_MEDIUM)
            .build()

        // Privacy rule: ONLY broadcast Service UUID. No device name, no user ID, no secrets.
        val data = AdvertiseData.Builder()
            .setIncludeDeviceName(false)
            .setIncludeTxPowerLevel(false)
            .addServiceUuid(ParcelUuid(serviceUuid))
            .build()

        val cb = object : AdvertiseCallback() {
            override fun onStartSuccess(settingsInEffect: AdvertiseSettings?) {
                emitBleState("advertising", "Advertising service UUID only")
            }

            override fun onStartFailure(errorCode: Int) {
                emitBleError("ADVERTISE_FAILED", "BLE advertise failed (code=$errorCode)")
            }
        }
        advertiseCallback = cb
        bleAdvertiser = advertiser
        return try {
            advertiser.startAdvertising(settings, data, cb)
            true
        } catch (e: SecurityException) {
            emitBleError("SECURITY_EXCEPTION", e.message ?: "Bluetooth advertise denied")
            false
        }
    }

    private val gattServerCallback = object : BluetoothGattServerCallback() {
        @SuppressLint("MissingPermission")
        override fun onConnectionStateChange(device: BluetoothDevice, status: Int, newState: Int) {
            if (newState == BluetoothProfile.STATE_CONNECTED) {
                val existing = connectedCentralDevice
                if (existing != null && existing.address != device.address) {
                    // Reject foreign peer overwrite while an active peer is already bound.
                    runCatching { gattServer?.cancelConnection(device) }
                    emitBleState("foreign_peer_rejected", "Rejected additional peer while session active")
                    return
                }
                connectedCentralDevice = device
                centralCccdSubscribed = false
                emitBleState("central_connected", "Central connected; waiting for CCCD subscription")
            } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                if (connectedCentralDevice?.address == device.address) {
                    connectedCentralDevice = null
                    centralCccdSubscribed = false
                    synchronized(txQueue) {
                        txQueue.clear()
                        txInFlight = false
                    }
                    packetFramer.reset()
                    emitBleConnection(connected = false, role = "peripheral", reason = "central_disconnected")
                }
            }
        }

        override fun onMtuChanged(device: BluetoothDevice, mtu: Int) {
            if (connectedCentralDevice?.address != device.address) return
            negotiatedMtu = max(23, mtu)
        }

        @SuppressLint("MissingPermission")
        override fun onCharacteristicWriteRequest(
            device: BluetoothDevice,
            requestId: Int,
            characteristic: BluetoothGattCharacteristic,
            preparedWrite: Boolean,
            responseNeeded: Boolean,
            offset: Int,
            value: ByteArray?,
        ) {
            val isAuthorizedPeer = connectedCentralDevice?.address == device.address
            if (!isAuthorizedPeer) {
                if (responseNeeded) {
                    gattServer?.sendResponse(
                        device,
                        requestId,
                        BluetoothGatt.GATT_REQUEST_NOT_SUPPORTED,
                        0,
                        null,
                    )
                }
                return
            }
            if (responseNeeded) {
                gattServer?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, 0, null)
            }
            if (characteristic.uuid == activeCharUuid && value != null) {
                val assembled = packetFramer.decodeFrame(value)
                if (assembled != null) {
                    emitBlePacket(assembled)
                }
            }
        }

        @SuppressLint("MissingPermission")
        override fun onDescriptorWriteRequest(
            device: BluetoothDevice,
            requestId: Int,
            descriptor: BluetoothGattDescriptor,
            preparedWrite: Boolean,
            responseNeeded: Boolean,
            offset: Int,
            value: ByteArray?,
        ) {
            val isAuthorizedPeer = connectedCentralDevice?.address == device.address
            if (!isAuthorizedPeer) {
                if (responseNeeded) {
                    gattServer?.sendResponse(
                        device,
                        requestId,
                        BluetoothGatt.GATT_REQUEST_NOT_SUPPORTED,
                        0,
                        null,
                    )
                }
                return
            }
            if (responseNeeded) {
                gattServer?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, 0, null)
            }
            if (descriptor.uuid == CCCD_UUID) {
                val enabled = value != null &&
                    value.contentEquals(BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE)
                if (enabled && !centralCccdSubscribed) {
                    centralCccdSubscribed = true
                    emitBleState("gatt_ready", "Peer subscribed to GATT notifications")
                    emitBleConnection(connected = true, role = "peripheral", reason = "gatt_ready")
                }
            }
        }

        override fun onNotificationSent(device: BluetoothDevice, status: Int) {
            synchronized(txQueue) {
                txInFlight = false
            }
            pumpNextTxFrame()
        }
    }

    // --- BLE Central (Scan + GATT Client) ---

    @SuppressLint("MissingPermission")
    private fun startScanningInternal(serviceUuidStr: String, charUuidStr: String): Boolean {
        stopBleInternal("restarting_central")
        if (missingBlePermissions().isNotEmpty()) {
            emitBleError("PERMISSION_DENIED", "Missing Bluetooth permissions")
            return false
        }
        val adapter = bluetoothAdapter
        if (adapter == null || !adapter.isEnabled) {
            emitBleError("BLUETOOTH_DISABLED", "Bluetooth is unavailable or disabled")
            return false
        }
        val scanner = adapter.bluetoothLeScanner
        if (scanner == null) {
            emitBleError("SCAN_UNSUPPORTED", "BluetoothLeScanner unavailable")
            return false
        }

        val serviceUuid = runCatching { UUID.fromString(serviceUuidStr) }.getOrNull() ?: return false
        val charUuid = runCatching { UUID.fromString(charUuidStr) }.getOrNull() ?: return false
        activeServiceUuid = serviceUuid
        activeCharUuid = charUuid
        activeRole = "central"
        negotiatedMtu = 23

        val filter = ScanFilter.Builder()
            .setServiceUuid(ParcelUuid(serviceUuid))
            .build()
        val settings = ScanSettings.Builder()
            .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
            .build()

        val cb = object : ScanCallback() {
            override fun onScanResult(callbackType: Int, result: ScanResult) {
                val device = result.device ?: return
                val addr = device.address ?: return
                val handle = addressToHandle.getOrPut(addr) {
                    val created = "peer_${nextHandleSeq++}"
                    discoveredDevices[created] = device
                    created
                }
                emitBlePeerDiscovered(handle, result.rssi)
            }

            override fun onScanFailed(errorCode: Int) {
                emitBleError("SCAN_FAILED", "BLE scan failed (code=$errorCode)")
            }
        }
        scanCallback = cb
        bleScanner = scanner
        return try {
            scanner.startScan(listOf(filter), settings, cb)
            emitBleState("scanning", "Scanning for Book Mode service UUID")
            true
        } catch (e: SecurityException) {
            emitBleError("SECURITY_EXCEPTION", e.message ?: "Bluetooth scan denied")
            false
        }
    }

    @SuppressLint("MissingPermission")
    private fun connectToPeerInternal(
        peerHandle: String,
        serviceUuidStr: String,
        charUuidStr: String,
    ): Boolean {
        if (missingBlePermissions().isNotEmpty()) {
            emitBleError("PERMISSION_DENIED", "Missing Bluetooth permissions")
            return false
        }
        val device = discoveredDevices[peerHandle]
        if (device == null) {
            emitBleError("PEER_NOT_FOUND", "Peer handle expired or unknown")
            return false
        }
        activeServiceUuid = runCatching { UUID.fromString(serviceUuidStr) }.getOrNull() ?: return false
        activeCharUuid = runCatching { UUID.fromString(charUuidStr) }.getOrNull() ?: return false
        activeRole = "central"

        // Stop active scan before opening GATT connection for stability
        stopScanOnly()

        gattClient?.close()
        gattClient = try {
            device.connectGatt(appContext, false, gattClientCallback, BluetoothDevice.TRANSPORT_LE)
        } catch (e: SecurityException) {
            emitBleError("SECURITY_EXCEPTION", e.message ?: "Bluetooth connect denied")
            return false
        }
        return gattClient != null
    }

    private val gattClientCallback = object : BluetoothGattCallback() {
        @SuppressLint("MissingPermission")
        override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
            if (status != BluetoothGatt.GATT_SUCCESS && newState == BluetoothProfile.STATE_DISCONNECTED) {
                cleanupGattClient("gatt_error_$status")
                return
            }
            if (newState == BluetoothProfile.STATE_CONNECTED) {
                emitBleState("gatt_connected", "Connected; negotiating MTU")
                if (!gatt.requestMtu(247)) {
                    gatt.discoverServices()
                }
            } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                cleanupGattClient("peer_disconnected")
            }
        }

        @SuppressLint("MissingPermission")
        override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) {
            negotiatedMtu = if (status == BluetoothGatt.GATT_SUCCESS) max(23, mtu) else 23
            gatt.discoverServices()
        }

        @SuppressLint("MissingPermission")
        override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
            if (status != BluetoothGatt.GATT_SUCCESS) {
                emitBleError("DISCOVER_FAILED", "Service discovery failed ($status)")
                cleanupGattClient("discover_failed")
                return
            }
            val service = activeServiceUuid?.let { gatt.getService(it) }
            val ch = activeCharUuid?.let { service?.getCharacteristic(it) }
            if (ch == null) {
                emitBleError("CHAR_NOT_FOUND", "Book Mode GATT characteristic missing")
                cleanupGattClient("char_missing")
                return
            }
            clientChar = ch
            gatt.setCharacteristicNotification(ch, true)
            val cccd = ch.getDescriptor(CCCD_UUID)
            if (cccd != null) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    gatt.writeDescriptor(cccd, BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE)
                } else {
                    @Suppress("DEPRECATION")
                    cccd.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                    @Suppress("DEPRECATION")
                    gatt.writeDescriptor(cccd)
                }
            } else {
                emitBleConnection(connected = true, role = "central", reason = "gatt_ready")
            }
        }

        override fun onDescriptorWrite(
            gatt: BluetoothGatt,
            descriptor: BluetoothGattDescriptor,
            status: Int,
        ) {
            if (descriptor.uuid == CCCD_UUID && status == BluetoothGatt.GATT_SUCCESS) {
                emitBleConnection(connected = true, role = "central", reason = "gatt_ready")
            }
        }

        override fun onCharacteristicWrite(
            gatt: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
            status: Int,
        ) {
            if (status != BluetoothGatt.GATT_SUCCESS) {
                synchronized(txQueue) {
                    txQueue.clear()
                    txInFlight = false
                }
                emitBleError("GATT_WRITE_FAILED", "GATT write failed (status=$status)")
                return
            }
            synchronized(txQueue) {
                txInFlight = false
            }
            pumpNextTxFrame()
        }

        override fun onCharacteristicChanged(
            gatt: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
            value: ByteArray,
        ) {
            handleClientNotification(characteristic, value)
        }

        @Deprecated("Deprecated on API 33+")
        @Suppress("DEPRECATION")
        override fun onCharacteristicChanged(
            gatt: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
        ) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                val v = characteristic.value ?: return
                handleClientNotification(characteristic, v)
            }
        }

        override fun onReadRemoteRssi(gatt: BluetoothGatt, rssi: Int, status: Int) {
            if (status == BluetoothGatt.GATT_SUCCESS) {
                emitBleRssi(rssi)
            }
        }
    }

    private fun handleClientNotification(
        characteristic: BluetoothGattCharacteristic,
        value: ByteArray,
    ) {
        if (characteristic.uuid != activeCharUuid) return
        val assembled = packetFramer.decodeFrame(value)
        if (assembled != null) {
            emitBlePacket(assembled)
        }
    }

    @SuppressLint("MissingPermission")
    private fun cleanupGattClient(reason: String) {
        clientChar = null
        synchronized(txQueue) {
            txQueue.clear()
            txInFlight = false
        }
        packetFramer.reset()
        try {
            gattClient?.close()
        } catch (_: Throwable) {
        }
        gattClient = null
        emitBleConnection(connected = false, role = "central", reason = reason)
    }

    // --- Packet transmission (chunked + queued) ---

    private fun enqueuePacket(payload: ByteArray): Boolean {
        val frames = packetFramer.encode(payload, negotiatedMtu)
        if (frames.isEmpty()) return false
        synchronized(txQueue) {
            txQueue.addAll(frames)
        }
        pumpNextTxFrame()
        return true
    }

    @SuppressLint("MissingPermission")
    private fun pumpNextTxFrame() {
        val frame: ByteArray = synchronized(txQueue) {
            if (txInFlight || txQueue.isEmpty()) return
            txInFlight = true
            txQueue.removeFirst()
        }

        val role = activeRole
        val sent = try {
            if (role == "central") {
                val gatt = gattClient
                val ch = clientChar
                if (gatt == null || ch == null) {
                    false
                } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    val res = gatt.writeCharacteristic(
                        ch,
                        frame,
                        BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT,
                    )
                    res == BluetoothGatt.GATT_SUCCESS
                } else {
                    @Suppress("DEPRECATION")
                    ch.writeType = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
                    @Suppress("DEPRECATION")
                    ch.value = frame
                    @Suppress("DEPRECATION")
                    gatt.writeCharacteristic(ch)
                }
            } else if (role == "peripheral") {
                val server = gattServer
                val ch = serverChar
                val dev = connectedCentralDevice
                if (server == null || ch == null || dev == null) {
                    false
                } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    val res = server.notifyCharacteristicChanged(dev, ch, false, frame)
                    res == BluetoothGatt.GATT_SUCCESS
                } else {
                    @Suppress("DEPRECATION")
                    ch.value = frame
                    @Suppress("DEPRECATION")
                    server.notifyCharacteristicChanged(dev, ch, false)
                }
            } else {
                false
            }
        } catch (_: SecurityException) {
            false
        }

        if (!sent) {
            synchronized(txQueue) {
                txInFlight = false
                txQueue.clear()
            }
            emitBleError("TX_FAILED", "Failed to write GATT frame")
        }
    }

    @SuppressLint("MissingPermission")
    private fun requestRssiInternal(): Boolean {
        val gatt = gattClient ?: return false
        return try {
            gatt.readRemoteRssi()
        } catch (_: SecurityException) {
            false
        }
    }

    @SuppressLint("MissingPermission")
    private fun stopScanOnly() {
        val cb = scanCallback
        scanCallback = null
        if (cb != null) {
            try {
                bleScanner?.stopScan(cb)
            } catch (_: Throwable) {
            }
        }
        bleScanner = null
    }

    @SuppressLint("MissingPermission")
    private fun stopBleInternal(reason: String) {
        val wasActive = activeRole != null || scanCallback != null || advertiseCallback != null ||
            gattClient != null || gattServer != null
        val prevRole = activeRole ?: "central"

        stopScanOnly()

        val advCb = advertiseCallback
        advertiseCallback = null
        if (advCb != null) {
            try {
                bleAdvertiser?.stopAdvertising(advCb)
            } catch (_: Throwable) {
            }
        }
        bleAdvertiser = null

        try {
            gattClient?.disconnect()
            gattClient?.close()
        } catch (_: Throwable) {
        }
        gattClient = null
        clientChar = null

        try {
            gattServer?.clearServices()
            gattServer?.close()
        } catch (_: Throwable) {
        }
        gattServer = null
        serverChar = null
        connectedCentralDevice = null
        centralCccdSubscribed = false

        discoveredDevices.clear()
        addressToHandle.clear()
        synchronized(txQueue) {
            txQueue.clear()
            txInFlight = false
        }
        packetFramer.reset()
        activeRole = null
        activeServiceUuid = null
        activeCharUuid = null

        if (wasActive && reason != "restarting_central" && reason != "restarting_peripheral") {
            emitBleConnection(connected = false, role = prevRole, reason = reason)
        }
    }

    // --- Motion sensors (foreground Book Mode only) ---

    private fun startMotionSensorsInternal(samplingPeriodUs: Int): Boolean {
        stopMotionSensorsInternal()
        val sm = sensorManager ?: return false
        val period = samplingPeriodUs.coerceIn(10_000, 100_000)

        val rotSensor = sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
            ?: sm.getDefaultSensor(Sensor.TYPE_GAME_ROTATION_VECTOR)
        val gyroSensor = sm.getDefaultSensor(Sensor.TYPE_GYROSCOPE)
        val accelSensor = sm.getDefaultSensor(Sensor.TYPE_LINEAR_ACCELERATION)
            ?: sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)

        if (rotSensor == null && gyroSensor == null && accelSensor == null) {
            return false
        }

        hasRotationVector = rotSensor != null
        hasGyroscope = gyroSensor != null
        latestQuat[0] = 0f; latestQuat[1] = 0f; latestQuat[2] = 0f; latestQuat[3] = 1f
        latestGyro.fill(0f)
        latestAccel.fill(0f)
        lastMotionEmitMs = 0L

        if (rotSensor != null) sm.registerListener(this, rotSensor, period)
        if (gyroSensor != null) sm.registerListener(this, gyroSensor, period)
        if (accelSensor != null) sm.registerListener(this, accelSensor, period)
        sensorsActive = true
        return true
    }

    private fun stopMotionSensorsInternal() {
        if (!sensorsActive) return
        try {
            sensorManager?.unregisterListener(this)
        } catch (_: Throwable) {
        }
        sensorsActive = false
    }

    private fun stopAllInternal(reason: String) {
        stopMotionSensorsInternal()
        stopBleInternal(reason)
    }

    override fun onSensorChanged(event: SensorEvent) {
        if (!sensorsActive) return
        when (event.sensor.type) {
            Sensor.TYPE_ROTATION_VECTOR, Sensor.TYPE_GAME_ROTATION_VECTOR -> {
                val x = event.values.getOrElse(0) { 0f }
                val y = event.values.getOrElse(1) { 0f }
                val z = event.values.getOrElse(2) { 0f }
                val w = if (event.values.size >= 4 && event.values[3] != 0f) {
                    event.values[3]
                } else {
                    val t = 1f - x * x - y * y - z * z
                    if (t > 0f) sqrt(t) else 0f
                }
                latestQuat[0] = x
                latestQuat[1] = y
                latestQuat[2] = z
                latestQuat[3] = w
            }
            Sensor.TYPE_GYROSCOPE -> {
                latestGyro[0] = event.values.getOrElse(0) { 0f }
                latestGyro[1] = event.values.getOrElse(1) { 0f }
                latestGyro[2] = event.values.getOrElse(2) { 0f }
            }
            Sensor.TYPE_LINEAR_ACCELERATION, Sensor.TYPE_ACCELEROMETER -> {
                latestAccel[0] = event.values.getOrElse(0) { 0f }
                latestAccel[1] = event.values.getOrElse(1) { 0f }
                latestAccel[2] = event.values.getOrElse(2) { 0f }
            }
        }

        val nowMs = System.currentTimeMillis()
        if (nowMs - lastMotionEmitMs < 33L) return
        lastMotionEmitMs = nowMs

        val snapshot = mapOf<String, Any>(
            "timestampMs" to nowMs,
            "qx" to latestQuat[0].toDouble(),
            "qy" to latestQuat[1].toDouble(),
            "qz" to latestQuat[2].toDouble(),
            "qw" to latestQuat[3].toDouble(),
            "gx" to latestGyro[0].toDouble(),
            "gy" to latestGyro[1].toDouble(),
            "gz" to latestGyro[2].toDouble(),
            "ax" to latestAccel[0].toDouble(),
            "ay" to latestAccel[1].toDouble(),
            "az" to latestAccel[2].toDouble(),
            "hasRotationVector" to hasRotationVector,
            "hasGyroscope" to hasGyroscope,
        )
        mainHandler.post {
            motionEventSink?.success(snapshot)
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    // --- Main-thread EventChannel emitters ---

    private fun emitBleState(status: String, message: String) {
        val payload = mapOf<String, Any>(
            "type" to "state",
            "status" to status,
            "message" to message,
            "timestampMs" to System.currentTimeMillis(),
        )
        mainHandler.post { bleEventSink?.success(payload) }
    }

    private fun emitBlePeerDiscovered(peerHandle: String, rssi: Int) {
        val payload = mapOf<String, Any>(
            "type" to "peer_discovered",
            "peerHandle" to peerHandle,
            "rssi" to rssi,
            "timestampMs" to System.currentTimeMillis(),
        )
        mainHandler.post { bleEventSink?.success(payload) }
    }

    private fun emitBleConnection(connected: Boolean, role: String, reason: String) {
        val payload = mapOf<String, Any>(
            "type" to "connection",
            "connected" to connected,
            "role" to role,
            "reason" to reason,
            "timestampMs" to System.currentTimeMillis(),
        )
        mainHandler.post { bleEventSink?.success(payload) }
    }

    private fun emitBlePacket(bytes: ByteArray) {
        val payload = mapOf<String, Any>(
            "type" to "packet",
            "payload" to bytes,
            "timestampMs" to System.currentTimeMillis(),
        )
        mainHandler.post { bleEventSink?.success(payload) }
    }

    private fun emitBleRssi(rssi: Int) {
        val payload = mapOf<String, Any>(
            "type" to "rssi",
            "rssi" to rssi,
            "timestampMs" to System.currentTimeMillis(),
        )
        mainHandler.post { bleEventSink?.success(payload) }
    }

    private fun emitBleError(code: String, message: String) {
        val payload = mapOf<String, Any>(
            "type" to "error",
            "code" to code,
            "message" to message,
            "timestampMs" to System.currentTimeMillis(),
        )
        mainHandler.post { bleEventSink?.success(payload) }
    }

    companion object {
        private const val METHOD_CHANNEL = "com.albumcapdoi.poc/nearby_book/methods"
        private const val BLE_EVENT_CHANNEL = "com.albumcapdoi.poc/nearby_book/ble_events"
        private const val MOTION_EVENT_CHANNEL = "com.albumcapdoi.poc/nearby_book/motion_events"
        private const val REQUEST_CODE_BLE_PERMISSIONS = 49102
        private val CCCD_UUID: UUID = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
    }
}

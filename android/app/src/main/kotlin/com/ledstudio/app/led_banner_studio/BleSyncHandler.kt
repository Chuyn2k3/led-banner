package com.ledstudio.app.led_banner_studio

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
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
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import android.os.SystemClock
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.ArrayDeque
import java.util.Locale
import java.util.UUID

/**
 * BLE Crowd-Sync GATT host & guest bridge for `com.ledstudio.app/ble_sync`.
 *
 * Uses the same deterministic 128-bit FNV-1a service UUID, characteristic UUIDs,
 * and 17-byte big-endian ping-pong packet format as iOS `AppDelegate.swift` for
 * cross-platform iOS <-> Android Crowd-Sync interoperability.
 */
class BleSyncHandler(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler,
    PluginRegistry.RequestPermissionsResultListener {

    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val bluetoothManager: BluetoothManager? =
        activity.applicationContext.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager

    private var isDisposed = false

    // Host state
    private var gattServer: BluetoothGattServer? = null
    private var advertiser: BluetoothLeAdvertiser? = null
    private var activeAdvertiseCallback: AdvertiseCallback? = null
    private var hostServiceUuid: UUID? = null
    @Volatile
    private var hostPayloadBytes: ByteArray = ByteArray(0)
    private var hostPingCharacteristic: BluetoothGattCharacteristic? = null
    private var pendingHostResult: MethodChannel.Result? = null
    private var hostTimeoutRunnable: Runnable? = null
    private var pendingHostPermissionRoom: String? = null
    private var pendingHostPermissionPayload: String? = null
    private var pendingHostPermissionGeneration = 0
    @Volatile
    private var hostStartGeneration = 0
    private var isHostNotificationInFlight = false
    private val pendingNotifications = ArrayDeque<Pair<BluetoothDevice, ByteArray>>()

    // Guest state
    private var scanner: BluetoothLeScanner? = null
    private var activeGatt: BluetoothGatt? = null
    private var targetServiceUuid: UUID? = null
    private var payloadCharacteristic: BluetoothGattCharacteristic? = null
    private var pingCharacteristic: BluetoothGattCharacteristic? = null
    private var receivedPayload: String? = null
    private val pingSamples = ArrayList<Map<String, Long>>(TARGET_PING_ROUNDS)
    private var currentRound = 0
    private var currentRoundT1: Long? = null
    private var pendingJoinResult: MethodChannel.Result? = null
    private var joinTimeoutRunnable: Runnable? = null
    private var pendingJoinPermissionRoom: String? = null
    private var isScanning = false
    private var isConnectingOrConnected = false

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        mainHandler.post {
            if (isDisposed) {
                result.error("ble_unavailable", "BLE handler released.", null)
                return@post
            }
            when (call.method) {
                "startHostAdvertising" -> handleStartHostAdvertising(call, result)
                "updateHostPayload" -> {
                    val payload = call.argument<String>("payload")
                    if (payload == null) {
                        result.error("ble_connection_failed", "Missing payload.", null)
                    } else {
                        hostPayloadBytes = payload.toByteArray(Charsets.UTF_8)
                        result.success(null)
                    }
                }
                "stopHostAdvertising" -> {
                    stopHostInternal(pendingErrorCode = null, pendingErrorMessage = null)
                    result.success(null)
                }
                "connectAndSampleBle" -> handleConnectAndSampleBle(call, result)
                "cancelJoin" -> {
                    stopJoinInternal(
                        errorCode = "ble_connection_failed",
                        errorMessage = "BLE join cancelled.",
                    )
                    result.success(null)
                }
                "getMonotonicClockMs" -> result.success(monotonicMs())
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        when (requestCode) {
            REQUEST_CODE_BLE_HOST -> {
                val room = pendingHostPermissionRoom
                val payload = pendingHostPermissionPayload
                val generation = pendingHostPermissionGeneration
                pendingHostPermissionRoom = null
                pendingHostPermissionPayload = null

                if (pendingHostResult == null || isDisposed || generation != hostStartGeneration) {
                    return true
                }
                val allGranted = grantResults.isNotEmpty() &&
                    grantResults.all { it == PackageManager.PERMISSION_GRANTED }
                if (!allGranted || room == null || payload == null) {
                    stopHostInternal(
                        pendingErrorCode = "ble_unavailable",
                        pendingErrorMessage = "Bluetooth advertising permissions were denied.",
                    )
                    return true
                }
                startHostGattAndAdvertise(room, payload, generation)
                return true
            }

            REQUEST_CODE_BLE_JOIN -> {
                val room = pendingJoinPermissionRoom
                pendingJoinPermissionRoom = null

                if (pendingJoinResult == null || isDisposed) {
                    return true
                }
                val allGranted = grantResults.isNotEmpty() &&
                    grantResults.all { it == PackageManager.PERMISSION_GRANTED }
                if (!allGranted || room == null) {
                    stopJoinInternal(
                        errorCode = "ble_unavailable",
                        errorMessage = "Bluetooth scanning permissions were denied.",
                    )
                    return true
                }
                startGuestScan(room)
                return true
            }

            else -> return false
        }
    }

    // MARK: - Host Advertising

    private fun handleStartHostAdvertising(call: MethodCall, result: MethodChannel.Result) {
        val rawRoom = call.argument<String>("roomCode")
        val payload = call.argument<String>("payload")
        if (rawRoom == null || payload == null) {
            result.error("ble_connection_failed", "Missing roomCode or payload.", null)
            return
        }
        val roomCode = rawRoom.trim().uppercase(Locale.US)
        if (roomCode.isEmpty()) {
            result.error("ble_connection_failed", "Room code cannot be empty.", null)
            return
        }

        stopHostInternal(
            pendingErrorCode = "ble_connection_failed",
            pendingErrorMessage = "Superseded by a newer host advertising request.",
        )

        val adapter = checkBleAdapterOrNull()
        if (adapter == null) {
            result.error("ble_unavailable", "Bluetooth Low Energy is unavailable or disabled.", null)
            return
        }

        val generation = ++hostStartGeneration
        pendingHostResult = result
        val timeout = Runnable {
            if (generation == hostStartGeneration && pendingHostResult != null) {
                val currentAdapter = bluetoothManager?.adapter
                val code = if (currentAdapter != null && currentAdapter.isEnabled) {
                    "ble_connection_failed"
                } else {
                    "ble_unavailable"
                }
                stopHostInternal(
                    pendingErrorCode = code,
                    pendingErrorMessage = "Timed out starting BLE host advertising.",
                )
            }
        }
        hostTimeoutRunnable = timeout
        mainHandler.postDelayed(timeout, HOST_TIMEOUT_MS)

        val requiredPermissions = hostPermissions()
        if (!hasPermissions(requiredPermissions)) {
            if (activity.isFinishing || activity.isDestroyed) {
                stopHostInternal(
                    pendingErrorCode = "ble_unavailable",
                    pendingErrorMessage = "Bluetooth advertising permissions are missing.",
                )
                return
            }
            pendingHostPermissionRoom = roomCode
            pendingHostPermissionPayload = payload
            pendingHostPermissionGeneration = generation
            ActivityCompat.requestPermissions(
                activity,
                requiredPermissions,
                REQUEST_CODE_BLE_HOST,
            )
            return
        }

        startHostGattAndAdvertise(roomCode, payload, generation)
    }

    @SuppressLint("MissingPermission")
    private fun startHostGattAndAdvertise(roomCode: String, payload: String, generation: Int) {
        if (isDisposed || generation != hostStartGeneration) {
            return
        }
        val adapter = checkBleAdapterOrNull()
        if (adapter == null) {
            stopHostInternal(
                pendingErrorCode = "ble_unavailable",
                pendingErrorMessage = "Bluetooth Low Energy is unavailable or disabled.",
            )
            return
        }

        val bleAdvertiser = adapter.bluetoothLeAdvertiser
        if (bleAdvertiser == null) {
            stopHostInternal(
                pendingErrorCode = "ble_unavailable",
                pendingErrorMessage = "BLE peripheral advertising is not supported on this device.",
            )
            return
        }

        val manager = bluetoothManager
        if (manager == null) {
            stopHostInternal(
                pendingErrorCode = "ble_unavailable",
                pendingErrorMessage = "BluetoothManager is unavailable.",
            )
            return
        }

        val serviceUuid = serviceUUID(roomCode)
        hostServiceUuid = serviceUuid
        hostPayloadBytes = payload.toByteArray(Charsets.UTF_8)
        advertiser = bleAdvertiser
        isHostNotificationInFlight = false
        pendingNotifications.clear()

        val server = try {
            manager.openGattServer(activity.applicationContext, createGattServerCallback(generation))
        } catch (se: SecurityException) {
            stopHostInternal(
                pendingErrorCode = "ble_unavailable",
                pendingErrorMessage = "Bluetooth connect permission denied: ${se.localizedMessage}",
            )
            return
        }

        if (server == null) {
            stopHostInternal(
                pendingErrorCode = "ble_connection_failed",
                pendingErrorMessage = "Failed to open BluetoothGattServer.",
            )
            return
        }
        gattServer = server

        val payloadChar = BluetoothGattCharacteristic(
            PAYLOAD_CHARACTERISTIC_UUID,
            BluetoothGattCharacteristic.PROPERTY_READ,
            BluetoothGattCharacteristic.PERMISSION_READ,
        )
        val pingChar = BluetoothGattCharacteristic(
            PING_CHARACTERISTIC_UUID,
            BluetoothGattCharacteristic.PROPERTY_WRITE or
                BluetoothGattCharacteristic.PROPERTY_NOTIFY,
            BluetoothGattCharacteristic.PERMISSION_WRITE,
        )
        val cccd = BluetoothGattDescriptor(
            CCCD_UUID,
            BluetoothGattDescriptor.PERMISSION_READ or
                BluetoothGattDescriptor.PERMISSION_WRITE,
        )
        pingChar.addDescriptor(cccd)
        hostPingCharacteristic = pingChar

        val service = BluetoothGattService(
            serviceUuid,
            BluetoothGattService.SERVICE_TYPE_PRIMARY,
        )
        service.addCharacteristic(payloadChar)
        service.addCharacteristic(pingChar)

        val added = try {
            server.addService(service)
        } catch (se: SecurityException) {
            stopHostInternal(
                pendingErrorCode = "ble_unavailable",
                pendingErrorMessage = "Bluetooth permission denied: ${se.localizedMessage}",
            )
            return
        }

        if (!added) {
            stopHostInternal(
                pendingErrorCode = "ble_connection_failed",
                pendingErrorMessage = "Failed to register Crowd-Sync GATT service.",
            )
        }
    }

    @SuppressLint("MissingPermission")
    private fun beginBleAdvertising(serviceUuid: UUID, expectedGeneration: Int) {
        if (isDisposed || expectedGeneration != hostStartGeneration) return
        val bleAdvertiser = advertiser ?: return
        val settings = AdvertiseSettings.Builder()
            .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
            .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_HIGH)
            .setConnectable(true)
            .setTimeout(0)
            .build()

        // Keep device name out of primary packet so 128-bit UUID stays within 31-byte legacy limit.
        val data = AdvertiseData.Builder()
            .setIncludeDeviceName(false)
            .addServiceUuid(ParcelUuid(serviceUuid))
            .build()

        val callback = createAdvertiseCallback(expectedGeneration)
        activeAdvertiseCallback = callback

        try {
            bleAdvertiser.startAdvertising(settings, data, callback)
        } catch (se: SecurityException) {
            stopHostInternal(
                pendingErrorCode = "ble_unavailable",
                pendingErrorMessage = "Bluetooth advertise permission denied: ${se.localizedMessage}",
            )
        } catch (t: Throwable) {
            stopHostInternal(
                pendingErrorCode = "ble_connection_failed",
                pendingErrorMessage = "Failed to start BLE advertising: ${t.localizedMessage}",
            )
        }
    }

    private fun createAdvertiseCallback(expectedGeneration: Int): AdvertiseCallback =
        object : AdvertiseCallback() {
            override fun onStartSuccess(settingsInEffect: AdvertiseSettings?) {
                mainHandler.post {
                    val gen = expectedGeneration
                    if (isDisposed || gen != hostStartGeneration) return@post
                    if (pendingHostResult != null) {
                        completeHostSuccess()
                    }
                }
            }

            override fun onStartFailure(errorCode: Int) {
                mainHandler.post {
                    val gen = expectedGeneration
                    if (isDisposed || gen != hostStartGeneration) return@post
                    stopHostInternal(
                        pendingErrorCode = "ble_connection_failed",
                        pendingErrorMessage = "BLE advertising failed to start (code $errorCode).",
                    )
                }
            }
        }

    private fun createGattServerCallback(expectedGeneration: Int): BluetoothGattServerCallback =
        object : BluetoothGattServerCallback() {
            @SuppressLint("MissingPermission")
            override fun onServiceAdded(status: Int, service: BluetoothGattService?) {
                mainHandler.post {
                    val gen = expectedGeneration
                    if (isDisposed || gen != hostStartGeneration || pendingHostResult == null) {
                        return@post
                    }
                    if (status != BluetoothGatt.GATT_SUCCESS) {
                        stopHostInternal(
                            pendingErrorCode = "ble_connection_failed",
                            pendingErrorMessage = "Failed to add GATT service (status $status).",
                        )
                        return@post
                    }
                    val uuid = hostServiceUuid ?: return@post
                    beginBleAdvertising(uuid, gen)
                }
            }

            @SuppressLint("MissingPermission")
            override fun onCharacteristicReadRequest(
                device: BluetoothDevice,
                requestId: Int,
                offset: Int,
                characteristic: BluetoothGattCharacteristic,
            ) {
                if (isDisposed || expectedGeneration != hostStartGeneration) return
                if (characteristic.uuid != PAYLOAD_CHARACTERISTIC_UUID) {
                    runCatching {
                        gattServer?.sendResponse(
                            device,
                            requestId,
                            BluetoothGatt.GATT_REQUEST_NOT_SUPPORTED,
                            offset,
                            null,
                        )
                    }
                    return
                }
                val data = hostPayloadBytes
                if (offset < 0 || offset > data.size) {
                    runCatching {
                        gattServer?.sendResponse(
                            device,
                            requestId,
                            BluetoothGatt.GATT_INVALID_OFFSET,
                            offset,
                            null,
                        )
                    }
                    return
                }
                val slice = data.copyOfRange(offset, data.size)
                runCatching {
                    gattServer?.sendResponse(
                        device,
                        requestId,
                        BluetoothGatt.GATT_SUCCESS,
                        offset,
                        slice,
                    )
                }
            }

            @SuppressLint("MissingPermission")
            override fun onDescriptorReadRequest(
                device: BluetoothDevice,
                requestId: Int,
                offset: Int,
                descriptor: BluetoothGattDescriptor,
            ) {
                if (isDisposed || expectedGeneration != hostStartGeneration) return
                val responseStatus = if (descriptor.uuid == CCCD_UUID) {
                    BluetoothGatt.GATT_SUCCESS
                } else {
                    BluetoothGatt.GATT_REQUEST_NOT_SUPPORTED
                }
                runCatching {
                    gattServer?.sendResponse(
                        device,
                        requestId,
                        responseStatus,
                        offset,
                        BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE,
                    )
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
                if (isDisposed || expectedGeneration != hostStartGeneration) return
                if (responseNeeded) {
                    val status = if (descriptor.uuid == CCCD_UUID) {
                        BluetoothGatt.GATT_SUCCESS
                    } else {
                        BluetoothGatt.GATT_REQUEST_NOT_SUPPORTED
                    }
                    runCatching {
                        gattServer?.sendResponse(device, requestId, status, offset, value)
                    }
                }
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
                if (isDisposed || expectedGeneration != hostStartGeneration) return
                if (characteristic.uuid != PING_CHARACTERISTIC_UUID) {
                    if (responseNeeded) {
                        runCatching {
                            gattServer?.sendResponse(
                                device,
                                requestId,
                                BluetoothGatt.GATT_REQUEST_NOT_SUPPORTED,
                                offset,
                                null,
                            )
                        }
                    }
                    return
                }

                val t2 = monotonicMs()
                val roundByte: Byte = if (value != null && value.isNotEmpty()) value[0] else 0
                if (responseNeeded) {
                    runCatching {
                        gattServer?.sendResponse(
                            device,
                            requestId,
                            BluetoothGatt.GATT_SUCCESS,
                            offset,
                            value,
                        )
                    }
                }

                val t3 = monotonicMs()
                val packet = ByteBuffer.allocate(PING_RESPONSE_BYTES)
                    .order(ByteOrder.BIG_ENDIAN)
                    .put(roundByte)
                    .putLong(t2)
                    .putLong(t3)
                    .array()

                mainHandler.post {
                    if (isDisposed || expectedGeneration != hostStartGeneration) return@post
                    enqueueHostNotification(device, packet)
                }
            }

            override fun onNotificationSent(device: BluetoothDevice, status: Int) {
                mainHandler.post {
                    if (isDisposed || expectedGeneration != hostStartGeneration) return@post
                    isHostNotificationInFlight = false
                    flushHostNotifications()
                }
            }
        }

    private fun enqueueHostNotification(device: BluetoothDevice, packet: ByteArray) {
        if (isDisposed || gattServer == null || hostPingCharacteristic == null) return
        pendingNotifications.addLast(device to packet)
        flushHostNotifications()
    }

    @SuppressLint("MissingPermission")
    private fun flushHostNotifications() {
        if (isHostNotificationInFlight) return
        val server = gattServer ?: run {
            pendingNotifications.clear()
            return
        }
        val pingChar = hostPingCharacteristic ?: run {
            pendingNotifications.clear()
            return
        }
        while (pendingNotifications.isNotEmpty()) {
            val (device, packet) = pendingNotifications.removeFirst()
            val dispatched = try {
                sendNotify(server, device, pingChar, packet)
            } catch (_: Throwable) {
                false
            }
            if (dispatched) {
                isHostNotificationInFlight = true
                break
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun sendNotify(
        server: BluetoothGattServer,
        device: BluetoothDevice,
        characteristic: BluetoothGattCharacteristic,
        packet: ByteArray,
    ): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            server.notifyCharacteristicChanged(device, characteristic, false, packet) ==
                BluetoothGatt.GATT_SUCCESS
        } else {
            @Suppress("DEPRECATION")
            run {
                characteristic.value = packet
                server.notifyCharacteristicChanged(device, characteristic, false)
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun stopHostInternal(pendingErrorCode: String?, pendingErrorMessage: String?) {
        hostStartGeneration += 1
        hostTimeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        hostTimeoutRunnable = null
        pendingHostPermissionRoom = null
        pendingHostPermissionPayload = null
        isHostNotificationInFlight = false
        pendingNotifications.clear()
        hostPayloadBytes = ByteArray(0)

        activeAdvertiseCallback?.let { callback ->
            advertiser?.let { runCatching { it.stopAdvertising(callback) } }
        }
        activeAdvertiseCallback = null
        advertiser = null

        gattServer?.let { server ->
            runCatching { server.clearServices() }
            runCatching { server.close() }
        }
        gattServer = null
        hostPingCharacteristic = null
        hostServiceUuid = null

        if (pendingErrorCode != null && pendingHostResult != null) {
            completeHostError(
                pendingErrorCode,
                pendingErrorMessage ?: "Host advertising stopped.",
            )
        } else if (pendingHostResult != null) {
            completeHostError(
                "ble_connection_failed",
                "Host advertising was stopped.",
            )
        }
    }

    private fun completeHostSuccess() {
        hostTimeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        hostTimeoutRunnable = null
        val callback = pendingHostResult ?: return
        pendingHostResult = null
        callback.success(null)
    }

    private fun completeHostError(code: String, message: String) {
        hostTimeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        hostTimeoutRunnable = null
        val callback = pendingHostResult ?: return
        pendingHostResult = null
        callback.error(code, message, null)
    }

    // MARK: - Guest Scanning & Sampling

    private fun handleConnectAndSampleBle(call: MethodCall, result: MethodChannel.Result) {
        val rawRoom = call.argument<String>("roomCode")
        if (rawRoom == null) {
            result.error("ble_connection_failed", "Missing roomCode argument.", null)
            return
        }
        val roomCode = rawRoom.trim().uppercase(Locale.US)
        if (roomCode.isEmpty()) {
            result.error("ble_connection_failed", "Room code cannot be empty.", null)
            return
        }

        stopJoinInternal(
            errorCode = "ble_connection_failed",
            errorMessage = "Superseded by a newer BLE sync request.",
        )

        val adapter = checkBleAdapterOrNull()
        if (adapter == null) {
            result.error("ble_unavailable", "Bluetooth Low Energy is unavailable or disabled.", null)
            return
        }

        pendingJoinResult = result
        val timeout = Runnable {
            if (pendingJoinResult != null) {
                val currentAdapter = bluetoothManager?.adapter
                val code = if (currentAdapter != null && currentAdapter.isEnabled) {
                    "ble_connection_failed"
                } else {
                    "ble_unavailable"
                }
                stopJoinInternal(
                    errorCode = code,
                    errorMessage = "Timed out connecting or sampling BLE host.",
                )
            }
        }
        joinTimeoutRunnable = timeout
        mainHandler.postDelayed(timeout, JOIN_TIMEOUT_MS)

        val requiredPermissions = joinPermissions()
        if (!hasPermissions(requiredPermissions)) {
            if (activity.isFinishing || activity.isDestroyed) {
                stopJoinInternal(
                    errorCode = "ble_unavailable",
                    errorMessage = "Bluetooth scanning permissions are missing.",
                )
                return
            }
            pendingJoinPermissionRoom = roomCode
            ActivityCompat.requestPermissions(
                activity,
                requiredPermissions,
                REQUEST_CODE_BLE_JOIN,
            )
            return
        }

        startGuestScan(roomCode)
    }

    @SuppressLint("MissingPermission")
    private fun startGuestScan(roomCode: String) {
        val adapter = checkBleAdapterOrNull()
        if (adapter == null) {
            stopJoinInternal(
                errorCode = "ble_unavailable",
                errorMessage = "Bluetooth Low Energy is unavailable or disabled.",
            )
            return
        }

        val bleScanner = adapter.bluetoothLeScanner
        if (bleScanner == null) {
            stopJoinInternal(
                errorCode = "ble_unavailable",
                errorMessage = "Bluetooth LE scanner is unavailable.",
            )
            return
        }

        val serviceUuid = serviceUUID(roomCode)
        targetServiceUuid = serviceUuid
        scanner = bleScanner
        receivedPayload = null
        pingSamples.clear()
        currentRound = 0
        currentRoundT1 = null
        isConnectingOrConnected = false

        val filter = ScanFilter.Builder()
            .setServiceUuid(ParcelUuid(serviceUuid))
            .build()
        val settings = ScanSettings.Builder()
            .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
            .build()

        try {
            bleScanner.startScan(listOf(filter), settings, scanCallback)
            isScanning = true
        } catch (se: SecurityException) {
            stopJoinInternal(
                errorCode = "ble_unavailable",
                errorMessage = "Bluetooth scan permission denied: ${se.localizedMessage}",
            )
        } catch (t: Throwable) {
            stopJoinInternal(
                errorCode = "ble_connection_failed",
                errorMessage = "Failed to start BLE scan: ${t.localizedMessage}",
            )
        }
    }

    private val scanCallback = object : ScanCallback() {
        @SuppressLint("MissingPermission")
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            mainHandler.post {
                if (pendingJoinResult == null || isConnectingOrConnected || isDisposed) {
                    return@post
                }
                isConnectingOrConnected = true
                stopScannerOnly()

                val device = result.device
                try {
                    activeGatt = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        device.connectGatt(
                            activity.applicationContext,
                            false,
                            gattClientCallback,
                            BluetoothDevice.TRANSPORT_LE,
                        )
                    } else {
                        device.connectGatt(
                            activity.applicationContext,
                            false,
                            gattClientCallback,
                        )
                    }
                    if (activeGatt == null) {
                        stopJoinInternal(
                            errorCode = "ble_connection_failed",
                            errorMessage = "Failed to initiate GATT connection to BLE host.",
                        )
                    }
                } catch (se: SecurityException) {
                    stopJoinInternal(
                        errorCode = "ble_unavailable",
                        errorMessage = "Bluetooth connect permission denied: ${se.localizedMessage}",
                    )
                }
            }
        }

        override fun onScanFailed(errorCode: Int) {
            mainHandler.post {
                stopJoinInternal(
                    errorCode = "ble_connection_failed",
                    errorMessage = "BLE scan failed (code $errorCode).",
                )
            }
        }
    }

    private val gattClientCallback = object : BluetoothGattCallback() {
        @SuppressLint("MissingPermission")
        override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
            mainHandler.post {
                if (pendingJoinResult == null || gatt !== activeGatt) return@post
                if (status != BluetoothGatt.GATT_SUCCESS ||
                    newState == BluetoothProfile.STATE_DISCONNECTED
                ) {
                    stopJoinInternal(
                        errorCode = "ble_connection_failed",
                        errorMessage = "BLE connection failed or disconnected (status $status).",
                    )
                    return@post
                }
                if (newState == BluetoothProfile.STATE_CONNECTED) {
                    val requestedMtu = runCatching { gatt.requestMtu(REQUESTED_ATT_MTU) }
                        .getOrDefault(false)
                    if (!requestedMtu) {
                        val started = runCatching { gatt.discoverServices() }.getOrDefault(false)
                        if (!started) {
                            stopJoinInternal(
                                errorCode = "ble_connection_failed",
                                errorMessage = "Failed to discover GATT services.",
                            )
                        }
                    }
                }
            }
        }

        @SuppressLint("MissingPermission")
        override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) {
            mainHandler.post {
                if (pendingJoinResult == null || gatt !== activeGatt) return@post
                val started = runCatching { gatt.discoverServices() }.getOrDefault(false)
                if (!started) {
                    stopJoinInternal(
                        errorCode = "ble_connection_failed",
                        errorMessage = "Failed to discover GATT services after MTU negotiation.",
                    )
                }
            }
        }

        @SuppressLint("MissingPermission")
        override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
            mainHandler.post {
                if (pendingJoinResult == null || gatt !== activeGatt) return@post
                if (status != BluetoothGatt.GATT_SUCCESS) {
                    stopJoinInternal(
                        errorCode = "ble_connection_failed",
                        errorMessage = "GATT service discovery failed (status $status).",
                    )
                    return@post
                }
                val serviceUuid = targetServiceUuid
                val service = serviceUuid?.let { gatt.getService(it) }
                if (service == null) {
                    stopJoinInternal(
                        errorCode = "ble_connection_failed",
                        errorMessage = "Crowd-Sync GATT service not found on host.",
                    )
                    return@post
                }
                val payloadChar = service.getCharacteristic(PAYLOAD_CHARACTERISTIC_UUID)
                val pingChar = service.getCharacteristic(PING_CHARACTERISTIC_UUID)
                if (payloadChar == null || pingChar == null) {
                    stopJoinInternal(
                        errorCode = "ble_connection_failed",
                        errorMessage = "Required Crowd-Sync GATT characteristics are missing.",
                    )
                    return@post
                }
                payloadCharacteristic = payloadChar
                pingCharacteristic = pingChar

                val readStarted = runCatching { gatt.readCharacteristic(payloadChar) }
                    .getOrDefault(false)
                if (!readStarted) {
                    stopJoinInternal(
                        errorCode = "ble_connection_failed",
                        errorMessage = "Failed to initiate payload characteristic read.",
                    )
                }
            }
        }

        override fun onCharacteristicRead(
            gatt: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
            value: ByteArray,
            status: Int,
        ) {
            handleCharacteristicRead(gatt, characteristic, value, status)
        }

        @Deprecated("Deprecated in Java")
        @Suppress("DEPRECATION")
        override fun onCharacteristicRead(
            gatt: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
            status: Int,
        ) {
            handleCharacteristicRead(gatt, characteristic, characteristic.value ?: ByteArray(0), status)
        }

        @SuppressLint("MissingPermission")
        override fun onDescriptorWrite(
            gatt: BluetoothGatt,
            descriptor: BluetoothGattDescriptor,
            status: Int,
        ) {
            mainHandler.post {
                if (pendingJoinResult == null || gatt !== activeGatt) return@post
                if (status != BluetoothGatt.GATT_SUCCESS) {
                    stopJoinInternal(
                        errorCode = "ble_connection_failed",
                        errorMessage = "BLE ping notification subscription failed (status $status).",
                    )
                    return@post
                }
                currentRound = 0
                sendPingRound(0, gatt)
            }
        }

        override fun onCharacteristicWrite(
            gatt: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
            status: Int,
        ) {
            mainHandler.post {
                if (pendingJoinResult == null ||
                    gatt !== activeGatt ||
                    characteristic.uuid != PING_CHARACTERISTIC_UUID
                ) {
                    return@post
                }
                if (status != BluetoothGatt.GATT_SUCCESS) {
                    stopJoinInternal(
                        errorCode = "ble_connection_failed",
                        errorMessage = "Failed writing BLE ping round (status $status).",
                    )
                }
            }
        }

        override fun onCharacteristicChanged(
            gatt: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
            value: ByteArray,
        ) {
            handleCharacteristicChanged(gatt, characteristic, value)
        }

        @Deprecated("Deprecated in Java")
        @Suppress("DEPRECATION")
        override fun onCharacteristicChanged(
            gatt: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
        ) {
            handleCharacteristicChanged(gatt, characteristic, characteristic.value ?: ByteArray(0))
        }
    }

    @SuppressLint("MissingPermission")
    private fun handleCharacteristicRead(
        gatt: BluetoothGatt,
        characteristic: BluetoothGattCharacteristic,
        value: ByteArray,
        status: Int,
    ) {
        mainHandler.post {
            if (pendingJoinResult == null || gatt !== activeGatt) return@post
            if (status != BluetoothGatt.GATT_SUCCESS) {
                stopJoinInternal(
                    errorCode = "ble_connection_failed",
                    errorMessage = "GATT payload read failed (status $status).",
                )
                return@post
            }
            if (characteristic.uuid != PAYLOAD_CHARACTERISTIC_UUID) return@post

            val decoded = value.toString(Charsets.UTF_8)
            if (decoded.isEmpty()) {
                stopJoinInternal(
                    errorCode = "ble_connection_failed",
                    errorMessage = "Invalid host payload received over BLE.",
                )
                return@post
            }
            receivedPayload = decoded

            val pingChar = pingCharacteristic ?: run {
                stopJoinInternal(
                    errorCode = "ble_connection_failed",
                    errorMessage = "Missing ping characteristic.",
                )
                return@post
            }

            val notifySet = runCatching {
                gatt.setCharacteristicNotification(pingChar, true)
            }.getOrDefault(false)
            if (!notifySet) {
                stopJoinInternal(
                    errorCode = "ble_connection_failed",
                    errorMessage = "Unable to enable notifications on ping characteristic.",
                )
                return@post
            }

            val cccd = pingChar.getDescriptor(CCCD_UUID)
            if (cccd != null) {
                val writeOk = writeCccdEnableNotify(gatt, cccd)
                if (!writeOk) {
                    stopJoinInternal(
                        errorCode = "ble_connection_failed",
                        errorMessage = "Failed to subscribe to BLE ping notifications.",
                    )
                }
            } else {
                currentRound = 0
                sendPingRound(0, gatt)
            }
        }
    }

    private fun handleCharacteristicChanged(
        gatt: BluetoothGatt,
        characteristic: BluetoothGattCharacteristic,
        value: ByteArray,
    ) {
        val t4 = monotonicMs()
        mainHandler.post {
            if (pendingJoinResult == null || gatt !== activeGatt) return@post
            if (characteristic.uuid != PING_CHARACTERISTIC_UUID) return@post

            val t1 = currentRoundT1 ?: return@post
            if (value.size < PING_RESPONSE_BYTES) return@post

            val roundByte = value[0].toInt() and 0xFF
            if (roundByte != currentRound) return@post

            val buffer = ByteBuffer.wrap(value, 1, 16).order(ByteOrder.BIG_ENDIAN)
            val t2 = buffer.long
            val t3 = buffer.long

            pingSamples.add(
                mapOf(
                    "t1" to t1,
                    "t2" to t2,
                    "t3" to t3,
                    "t4" to t4,
                ),
            )
            currentRoundT1 = null

            if (pingSamples.size >= TARGET_PING_ROUNDS) {
                completeJoinSuccess()
            } else {
                currentRound += 1
                sendPingRound(currentRound, gatt)
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun writeCccdEnableNotify(
        gatt: BluetoothGatt,
        cccd: BluetoothGattDescriptor,
    ): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            gatt.writeDescriptor(
                cccd,
                BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE,
            ) == BluetoothGatt.GATT_SUCCESS
        } else {
            @Suppress("DEPRECATION")
            run {
                cccd.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                gatt.writeDescriptor(cccd)
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun sendPingRound(round: Int, gatt: BluetoothGatt) {
        val pingChar = pingCharacteristic ?: return
        val bytes = byteArrayOf((round and 0xFF).toByte())
        currentRoundT1 = monotonicMs()
        val writeOk = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            gatt.writeCharacteristic(
                pingChar,
                bytes,
                BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT,
            ) == BluetoothGatt.GATT_SUCCESS
        } else {
            @Suppress("DEPRECATION")
            run {
                pingChar.writeType = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
                pingChar.value = bytes
                gatt.writeCharacteristic(pingChar)
            }
        }
        if (!writeOk) {
            stopJoinInternal(
                errorCode = "ble_connection_failed",
                errorMessage = "Failed to initiate BLE ping write for round $round.",
            )
        }
    }

    private fun completeJoinSuccess() {
        val payload = receivedPayload
        if (payload == null) {
            stopJoinInternal(
                errorCode = "ble_connection_failed",
                errorMessage = "Missing host payload.",
            )
            return
        }
        val samplesCopy = ArrayList(pingSamples)
        val callback = pendingJoinResult
        pendingJoinResult = null
        stopJoinInternal(errorCode = null, errorMessage = null)
        callback?.success(
            mapOf(
                "payload" to payload,
                "samples" to samplesCopy,
            ),
        )
    }

    private fun completeJoinError(code: String, message: String) {
        val callback = pendingJoinResult ?: return
        pendingJoinResult = null
        callback.error(code, message, null)
    }

    @SuppressLint("MissingPermission")
    private fun stopScannerOnly() {
        if (isScanning) {
            isScanning = false
            scanner?.let { runCatching { it.stopScan(scanCallback) } }
        }
    }

    @SuppressLint("MissingPermission")
    private fun stopJoinInternal(errorCode: String?, errorMessage: String?) {
        joinTimeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        joinTimeoutRunnable = null
        pendingJoinPermissionRoom = null

        stopScannerOnly()
        scanner = null

        activeGatt?.let { gatt ->
            runCatching { gatt.disconnect() }
            runCatching { gatt.close() }
        }
        activeGatt = null
        payloadCharacteristic = null
        pingCharacteristic = null
        targetServiceUuid = null
        receivedPayload = null
        pingSamples.clear()
        currentRound = 0
        currentRoundT1 = null
        isConnectingOrConnected = false

        if (errorCode != null && pendingJoinResult != null) {
            completeJoinError(errorCode, errorMessage ?: "BLE sync failed.")
        }
    }

    // MARK: - Helpers

    private fun checkBleAdapterOrNull(): BluetoothAdapter? {
        if (!activity.packageManager.hasSystemFeature(PackageManager.FEATURE_BLUETOOTH_LE)) {
            return null
        }
        val adapter = bluetoothManager?.adapter ?: return null
        if (!adapter.isEnabled) {
            return null
        }
        return adapter
    }

    private fun hostPermissions(): Array<String> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(
                Manifest.permission.BLUETOOTH_ADVERTISE,
                Manifest.permission.BLUETOOTH_CONNECT,
            )
        } else {
            emptyArray()
        }
    }

    private fun joinPermissions(): Array<String> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(
                Manifest.permission.BLUETOOTH_SCAN,
                Manifest.permission.BLUETOOTH_CONNECT,
            )
        } else {
            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }
    }

    private fun hasPermissions(permissions: Array<String>): Boolean {
        for (permission in permissions) {
            if (ContextCompat.checkSelfPermission(activity, permission) !=
                PackageManager.PERMISSION_GRANTED
            ) {
                return false
            }
        }
        return true
    }

    fun dispose() {
        if (isDisposed) return
        isDisposed = true
        channel.setMethodCallHandler(null)
        stopHostInternal(
            pendingErrorCode = "ble_unavailable",
            pendingErrorMessage = "BLE handler was disposed.",
        )
        stopJoinInternal(
            errorCode = "ble_unavailable",
            errorMessage = "BLE handler was disposed.",
        )
    }

    companion object {
        private const val CHANNEL_NAME = "com.ledstudio.app/ble_sync"
        private const val REQUEST_CODE_BLE_HOST = 4102
        private const val REQUEST_CODE_BLE_JOIN = 4103
        private const val TARGET_PING_ROUNDS = 5
        private const val PING_RESPONSE_BYTES = 17
        private const val HOST_TIMEOUT_MS = 5_000L
        private const val JOIN_TIMEOUT_MS = 12_000L
        private const val REQUESTED_ATT_MTU = 512

        private val PAYLOAD_CHARACTERISTIC_UUID: UUID =
            UUID.fromString("7F4B1A10-3C2D-4E5F-8A9B-000000000001")
        private val PING_CHARACTERISTIC_UUID: UUID =
            UUID.fromString("7F4B1A10-3C2D-4E5F-8A9B-000000000002")
        private val CCCD_UUID: UUID =
            UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")

        private fun monotonicMs(): Long = SystemClock.uptimeMillis()

        internal fun serviceUUID(roomCode: String): UUID {
            val normalized = roomCode.trim().uppercase(Locale.US).toByteArray(Charsets.UTF_8)
            val high = fnv1a64(normalized, 0xCBF29CE484222325UL)
            val lowInput = normalized + byteArrayOf(0x5A, 0xA5.toByte())
            val low = fnv1a64(lowInput, 0x1000000001B355AAUL)

            val bytes = ByteBuffer.allocate(16)
                .order(ByteOrder.BIG_ENDIAN)
                .putLong(high.toLong())
                .putLong(low.toLong())
                .array()

            // RFC 4122 version 4 / variant 1 bit layout
            bytes[6] = ((bytes[6].toInt() and 0x0F) or 0x40).toByte()
            bytes[8] = ((bytes[8].toInt() and 0x3F) or 0x80).toByte()

            val uuidBuf = ByteBuffer.wrap(bytes).order(ByteOrder.BIG_ENDIAN)
            val msb = uuidBuf.long
            val lsb = uuidBuf.long
            return UUID(msb, lsb)
        }

        private fun fnv1a64(bytes: ByteArray, offsetBasis: ULong): ULong {
            var hash = offsetBasis
            val prime = 0x00000100000001B3UL
            for (byte in bytes) {
                hash = hash xor byte.toUByte().toULong()
                hash *= prime
            }
            return hash
        }
    }
}

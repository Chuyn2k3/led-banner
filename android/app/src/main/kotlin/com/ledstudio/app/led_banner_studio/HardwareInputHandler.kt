package com.ledstudio.app.led_banner_studio

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.KeyEvent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import kotlin.math.sqrt

/**
 * Streams physical volume-key cues and wrist-shake accelerometer cues over
 * `com.ledstudio.app/hardware_input_stream`.
 */
class HardwareInputHandler(
    private val context: Context,
    messenger: BinaryMessenger,
) : EventChannel.StreamHandler,
    SensorEventListener {

    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL_NAME)
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var isListening = false

    @Volatile
    private var isDisposed = false

    private var eventSink: EventChannel.EventSink? = null
    private var sensorManager: SensorManager? = null
    private var usingLinearAcceleration = false
    private var lastShakeTimeMs = 0L
    private val gravity = FloatArray(3)
    private var hasGravity = false

    init {
        eventChannel.setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        if (isDisposed) return
        stopSensorListener()

        eventSink = events
        isListening = true

        val manager = context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        sensorManager = manager
        if (manager != null) {
            val linear = manager.getDefaultSensor(Sensor.TYPE_LINEAR_ACCELERATION)
            if (linear != null) {
                usingLinearAcceleration = true
                manager.registerListener(
                    this,
                    linear,
                    SensorManager.SENSOR_DELAY_UI,
                    MAX_REPORT_LATENCY_US,
                )
            } else {
                val accelerometer = manager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
                if (accelerometer != null) {
                    usingLinearAcceleration = false
                    hasGravity = false
                    manager.registerListener(
                        this,
                        accelerometer,
                        SensorManager.SENSOR_DELAY_UI,
                        MAX_REPORT_LATENCY_US,
                    )
                }
            }
        }
    }

    override fun onCancel(arguments: Any?) {
        stopListening()
    }

    override fun onSensorChanged(event: SensorEvent?) {
        if (!isListening || isDisposed || event == null) return
        val values = event.values
        if (values.size < 3) return

        val ax: Float
        val ay: Float
        val az: Float
        if (usingLinearAcceleration || event.sensor.type == Sensor.TYPE_LINEAR_ACCELERATION) {
            ax = values[0]
            ay = values[1]
            az = values[2]
        } else {
            if (!hasGravity) {
                gravity[0] = values[0]
                gravity[1] = values[1]
                gravity[2] = values[2]
                hasGravity = true
                return
            }
            val alpha = GRAVITY_FILTER_ALPHA
            gravity[0] = alpha * gravity[0] + (1f - alpha) * values[0]
            gravity[1] = alpha * gravity[1] + (1f - alpha) * values[1]
            gravity[2] = alpha * gravity[2] + (1f - alpha) * values[2]
            ax = values[0] - gravity[0]
            ay = values[1] - gravity[1]
            az = values[2] - gravity[2]
        }

        val magnitude = sqrt((ax * ax + ay * ay + az * az).toDouble()).toFloat()
        if (!magnitude.isFinite() || magnitude < SHAKE_THRESHOLD_MPS2) {
            return
        }

        val nowMs = SystemClock.uptimeMillis()
        if ((nowMs - lastShakeTimeMs) >= SHAKE_COOLDOWN_MS) {
            lastShakeTimeMs = nowMs
            mainHandler.post {
                if (isListening && !isDisposed) {
                    eventSink?.success("wrist_shake")
                }
            }
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
        // No-op: shake thresholding does not depend on accuracy changes.
    }

    fun handleKeyDown(keyCode: Int): Boolean {
        if (!isListening || isDisposed) return false
        return when (keyCode) {
            KeyEvent.KEYCODE_VOLUME_DOWN -> {
                emitOnMain("volume_down")
                true
            }
            KeyEvent.KEYCODE_VOLUME_UP -> {
                emitOnMain("volume_up")
                true
            }
            else -> false
        }
    }

    private fun emitOnMain(eventName: String) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            if (isListening && !isDisposed) {
                eventSink?.success(eventName)
            }
        } else {
            mainHandler.post {
                if (isListening && !isDisposed) {
                    eventSink?.success(eventName)
                }
            }
        }
    }

    private fun stopSensorListener() {
        runCatching { sensorManager?.unregisterListener(this) }
        hasGravity = false
        gravity.fill(0f)
    }

    private fun stopListening() {
        isListening = false
        eventSink = null
        stopSensorListener()
        sensorManager = null
    }

    fun dispose() {
        if (isDisposed) return
        isDisposed = true
        stopListening()
        eventChannel.setStreamHandler(null)
    }

    companion object {
        private const val EVENT_CHANNEL_NAME = "com.ledstudio.app/hardware_input_stream"
        private const val GRAVITY_FILTER_ALPHA = 0.8f
        private const val SHAKE_THRESHOLD_MPS2 = 14.0f
        private const val SHAKE_COOLDOWN_MS = 800L
        private const val MAX_REPORT_LATENCY_US = 50_000
    }
}

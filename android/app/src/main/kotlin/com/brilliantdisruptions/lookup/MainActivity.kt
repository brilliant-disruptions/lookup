package com.brilliantdisruptions.lookup

import android.content.Context
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel

class MainActivity : FlutterActivity() {
  private var capture: LookUpCapture? = null

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    // Ambient light for night vision's red strength (lib/services/ambient_light.dart).
    EventChannel(flutterEngine.dartExecutor.binaryMessenger, "lookup/ambient_light")
      .setStreamHandler(AmbientLightHandler(getSystemService(Context.SENSOR_SERVICE) as SensorManager))
    // Compass check for the camera screens (lib/services/compass.dart).
    EventChannel(flutterEngine.dartExecutor.binaryMessenger, "lookup/compass")
      .setStreamHandler(CompassHandler(getSystemService(Context.SENSOR_SERVICE) as SensorManager))
    // Catch it: manual long exposures (lib/services/capture/native_capture.dart).
    capture = LookUpCapture(this, flutterEngine.dartExecutor.binaryMessenger, flutterEngine.renderer)
    // Timelapse: kept frames encoded as an H.264 .mp4 (lib/services/capture/).
    LookUpTimelapse(flutterEngine.dartExecutor.binaryMessenger)
  }

  override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
    super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    if (requestCode == LookUpCapture.PERMISSION_REQUEST) {
      capture?.onPermissionResult(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
    }
  }
}

/// Lux from the light sensor while Dart listens. Phones without one send
/// nothing, and night vision stays full red.
private class AmbientLightHandler(private val sensors: SensorManager) : EventChannel.StreamHandler, SensorEventListener {
  private var sink: EventChannel.EventSink? = null

  override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
    val light = sensors.getDefaultSensor(Sensor.TYPE_LIGHT) ?: return
    sink = events
    sensors.registerListener(this, light, SensorManager.SENSOR_DELAY_NORMAL)
  }

  override fun onCancel(arguments: Any?) {
    sensors.unregisterListener(this)
    sink = null
  }

  override fun onSensorChanged(event: SensorEvent) {
    sink?.success(mapOf("lux" to event.values[0].toDouble()))
  }

  override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) {}
}

/// The calibrated magnetic field in the device frame (µT) and the sensor's
/// own accuracy (SENSOR_STATUS_*: 0 unreliable … 3 high), at most ten times
/// a second. Dart compares it with the field that should be there.
private class CompassHandler(private val sensors: SensorManager) : EventChannel.StreamHandler, SensorEventListener {
  private var sink: EventChannel.EventSink? = null
  private var lastSent = 0L

  override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
    val field = sensors.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD) ?: return
    sink = events
    sensors.registerListener(this, field, SensorManager.SENSOR_DELAY_UI)
  }

  override fun onCancel(arguments: Any?) {
    sensors.unregisterListener(this)
    sink = null
  }

  override fun onSensorChanged(event: SensorEvent) {
    val now = event.timestamp
    if (now - lastSent < 100_000_000L) return
    lastSent = now
    sink?.success(listOf(event.values[0].toDouble(), event.values[1].toDouble(), event.values[2].toDouble(), event.accuracy.toDouble()))
  }

  override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) {}
}

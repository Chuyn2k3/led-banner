import Accelerate
import AVFoundation
import CoreBluetooth
import CoreMotion
import CoreVideo
import Flutter
import StoreKit
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var displayHardwareHandler: DisplayHardwareHandler?
  private var audioPcmHandler: AudioPcmHandler?
  private var bleSyncHandler: BleSyncHandler?
  private var qrScannerHandler: QrScannerHandler?
  private var videoExportHandler: VideoExportHandler?
  private var iapHandler: IapHandler?
  private var adsHandler: AdsHandler?
  private var hardwareInputHandler: HardwareInputHandler?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    if let controller = window?.rootViewController as? FlutterViewController {
      registerNativeChannels(messenger: controller.binaryMessenger)
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func applicationWillTerminate(_ application: UIApplication) {
    displayHardwareHandler?.cleanup()
    audioPcmHandler?.cleanup()
    bleSyncHandler?.cleanup()
    qrScannerHandler?.cleanup()
    videoExportHandler?.cleanup()
    iapHandler?.cleanup()
    hardwareInputHandler?.cleanup()
    super.applicationWillTerminate(application)
  }

  private func registerNativeChannels(messenger: FlutterBinaryMessenger) {
    let display = DisplayHardwareHandler(messenger: messenger)
    let audio = AudioPcmHandler(messenger: messenger)
    let ble = BleSyncHandler(messenger: messenger)
    let qrScanner = QrScannerHandler(messenger: messenger)
    let export = VideoExportHandler(messenger: messenger)
    let iap = IapHandler(messenger: messenger)
    let ads = AdsHandler(messenger: messenger)
    let hardwareInput = HardwareInputHandler(messenger: messenger)

    displayHardwareHandler = display
    audioPcmHandler = audio
    bleSyncHandler = ble
    qrScannerHandler = qrScanner
    videoExportHandler = export
    iapHandler = iap
    adsHandler = ads
    hardwareInputHandler = hardwareInput
  }
}

// MARK: - 1. Display Hardware Handler

private final class DisplayHardwareHandler {
  private let channel: FlutterMethodChannel
  private var savedBrightness: CGFloat?
  private var isBoosted = false

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.ledstudio.app/display_hardware",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  deinit {
    let originalBrightness = isBoosted ? savedBrightness : nil
    if Thread.isMainThread {
      restoreOnMain()
    } else {
      DispatchQueue.main.async {
        if let originalBrightness {
          UIScreen.main.brightness = originalBrightness
        }
        UIApplication.shared.isIdleTimerDisabled = false
      }
    }
  }

  func cleanup() {
    if Thread.isMainThread {
      restoreOnMain()
    } else {
      DispatchQueue.main.sync { [weak self] in
        self?.restoreOnMain()
      }
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "enterStageMaxBrightnessAndWakelock":
      DispatchQueue.main.async { [weak self] in
        guard let self else {
          result(nil)
          return
        }
        if !self.isBoosted {
          self.savedBrightness = UIScreen.main.brightness
          self.isBoosted = true
        }
        UIScreen.main.brightness = 1.0
        UIApplication.shared.isIdleTimerDisabled = true
        result(nil)
      }

    case "restoreBrightnessAndReleaseWakelock":
      DispatchQueue.main.async { [weak self] in
        self?.restoreOnMain()
        result(nil)
      }

    case "openAppSettings":
      DispatchQueue.main.async {
        if let url = URL(string: UIApplication.openSettingsURLString) {
          UIApplication.shared.open(url, options: [:]) { _ in }
        }
        result(nil)
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func restoreOnMain() {
    if isBoosted, let originalBrightness = savedBrightness {
      UIScreen.main.brightness = originalBrightness
    }
    savedBrightness = nil
    isBoosted = false
    UIApplication.shared.isIdleTimerDisabled = false
  }
}

// MARK: - 2. Audio PCM Handler

private final class AudioPcmHandler: NSObject, FlutterStreamHandler {
  private let methodChannel: FlutterMethodChannel
  private let eventChannel: FlutterEventChannel
  private let processingQueue = DispatchQueue(label: "com.ledstudio.app.audio_pcm")

  private let targetSampleRate: Double = 16_000.0
  private let chunkSize = 512

  private var eventSink: FlutterEventSink?
  private var audioEngine: AVAudioEngine?
  private var isRunning = false
  private var sampleBuffer: [Float] = []
  private var permissionGeneration = 0

  init(messenger: FlutterBinaryMessenger) {
    methodChannel = FlutterMethodChannel(
      name: "com.ledstudio.app/audio_pcm",
      binaryMessenger: messenger
    )
    eventChannel = FlutterEventChannel(
      name: "com.ledstudio.app/audio_pcm_stream",
      binaryMessenger: messenger
    )
    super.init()

    methodChannel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    eventChannel.setStreamHandler(self)
  }

  deinit {
    stopCaptureIdempotent()
  }

  func cleanup() {
    stopCaptureIdempotent()
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    DispatchQueue.main.async { [weak self] in
      self?.eventSink = events
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    DispatchQueue.main.async { [weak self] in
      self?.eventSink = nil
    }
    stopCaptureIdempotent()
    return nil
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "startPcmStream":
      startPcmStream(result: result)

    case "stopPcmStream":
      stopCaptureIdempotent()
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func startPcmStream(result: @escaping FlutterResult) {
    permissionGeneration += 1
    let generation = permissionGeneration

    if AVCaptureDevice.authorizationStatus(for: .audio) == .restricted {
      result(
        FlutterError(
          code: "permission_denied",
          message: "Microphone access is restricted on this device.",
          details: nil
        )
      )
      return
    }

    let session = AVAudioSession.sharedInstance()
    switch session.recordPermission {
    case .granted:
      beginCapture(result: result)

    case .denied:
      result(
        FlutterError(
          code: "permission_denied",
          message: "Microphone permission was denied.",
          details: nil
        )
      )

    case .undetermined:
      session.requestRecordPermission { [weak self] granted in
        DispatchQueue.main.async {
          guard let self else {
            result(
              FlutterError(
                code: "audio_input_unavailable",
                message: "Audio handler was released.",
                details: nil
              )
            )
            return
          }
          if generation != self.permissionGeneration {
            result(
              FlutterError(
                code: "audio_input_unavailable",
                message: "Microphone request was cancelled.",
                details: nil
              )
            )
            return
          }
          if !granted {
            result(
              FlutterError(
                code: "permission_denied",
                message: "Microphone permission was denied.",
                details: nil
              )
            )
            return
          }
          self.beginCapture(result: result)
        }
      }

    @unknown default:
      result(
        FlutterError(
          code: "permission_denied",
          message: "Microphone permission status is unavailable.",
          details: nil
        )
      )
    }
  }

  private func beginCapture(result: @escaping FlutterResult) {
    if isRunning {
      result(nil)
      return
    }

    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(
        .playAndRecord,
        mode: .measurement,
        options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothHFP]
      )
      try session.setPreferredSampleRate(targetSampleRate)
      try session.setActive(true)
    } catch {
      result(
        FlutterError(
          code: "audio_input_unavailable",
          message: "Unable to configure audio session: \(error.localizedDescription)",
          details: nil
        )
      )
      return
    }

    let engine = AVAudioEngine()
    let inputNode = engine.inputNode
    let inputFormat = inputNode.outputFormat(forBus: 0)

    guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
      try? session.setActive(false, options: .notifyOthersOnDeactivation)
      result(
        FlutterError(
          code: "audio_input_unavailable",
          message: "No active audio input hardware is available.",
          details: nil
        )
      )
      return
    }

    guard let targetFormat = AVAudioFormat(
      commonFormat: .pcmFormatFloat32,
      sampleRate: targetSampleRate,
      channels: 1,
      interleaved: false
    ),
    let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
      try? session.setActive(false, options: .notifyOthersOnDeactivation)
      result(
        FlutterError(
          code: "audio_input_unavailable",
          message: "Failed to initialize 16 kHz mono audio converter.",
          details: nil
        )
      )
      return
    }

    processingQueue.sync {
      sampleBuffer.removeAll(keepingCapacity: true)
      sampleBuffer.reserveCapacity(chunkSize * 4)
    }

    let ratio = targetFormat.sampleRate / inputFormat.sampleRate
    let maxExpectedInputFrames = 8192
    let convertedCapacity = AVAudioFrameCount(
      max(chunkSize * 2, Int(ceil(Double(maxExpectedInputFrames) * ratio)) + 64)
    )
    guard let convertedBuffer = AVAudioPCMBuffer(
      pcmFormat: targetFormat,
      frameCapacity: convertedCapacity
    ) else {
      try? session.setActive(false, options: .notifyOthersOnDeactivation)
      result(
        FlutterError(
          code: "audio_input_unavailable",
          message: "Failed to allocate 16 kHz mono audio buffer.",
          details: nil
        )
      )
      return
    }

    inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) {
      [weak self] buffer, _ in
      guard let self, buffer.frameLength > 0 else { return }

      convertedBuffer.frameLength = 0
      var convertError: NSError?
      var inputConsumed = false
      let status = converter.convert(to: convertedBuffer, error: &convertError) { _, outStatus in
        if inputConsumed {
          outStatus.pointee = .noDataNow
          return nil
        }
        inputConsumed = true
        outStatus.pointee = .haveData
        return buffer
      }

      guard status != .error,
            convertError == nil,
            convertedBuffer.frameLength > 0,
            let channelData = convertedBuffer.floatChannelData?[0] else {
        return
      }

      let frameCount = Int(convertedBuffer.frameLength)
      var samples = [Float](repeating: 0.0, count: frameCount)
      for i in 0..<frameCount {
        let value = channelData[i]
        samples[i] = value.isFinite ? min(1.0, max(-1.0, value)) : 0.0
      }

      self.processingQueue.async { [weak self] in
        guard let self else { return }
        self.sampleBuffer.append(contentsOf: samples)
        while self.sampleBuffer.count >= self.chunkSize {
          let chunkData = self.sampleBuffer[0..<self.chunkSize].withUnsafeBytes { Data($0) }
          self.sampleBuffer.removeFirst(self.chunkSize)
          let typedData = FlutterStandardTypedData(float32: chunkData)
          DispatchQueue.main.async { [weak self] in
            self?.eventSink?(typedData)
          }
        }
      }
    }

    engine.prepare()
    do {
      try engine.start()
      audioEngine = engine
      isRunning = true
      result(nil)
    } catch {
      inputNode.removeTap(onBus: 0)
      engine.stop()
      try? session.setActive(false, options: .notifyOthersOnDeactivation)
      result(
        FlutterError(
          code: "audio_input_unavailable",
          message: "Failed to start audio engine: \(error.localizedDescription)",
          details: nil
        )
      )
    }
  }

  private func stopCaptureIdempotent() {
    permissionGeneration += 1
    if let engine = audioEngine {
      engine.inputNode.removeTap(onBus: 0)
      engine.stop()
      audioEngine = nil
    }
    if isRunning {
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    isRunning = false
    processingQueue.async { [weak self] in
      self?.sampleBuffer.removeAll(keepingCapacity: false)
    }
  }
}

// MARK: - 3. BLE Crowd-Sync Handler

private final class BleSyncHandler: NSObject,
  CBPeripheralManagerDelegate,
  CBCentralManagerDelegate,
  CBPeripheralDelegate {

  private static let payloadCharacteristicUUID =
    CBUUID(string: "7F4B1A10-3C2D-4E5F-8A9B-000000000001")
  private static let pingCharacteristicUUID =
    CBUUID(string: "7F4B1A10-3C2D-4E5F-8A9B-000000000002")
  private static let targetPingRounds = 5

  private let channel: FlutterMethodChannel

  // Host state
  private var peripheralManager: CBPeripheralManager?
  private var hostServiceUUID: CBUUID?
  private var hostRoomCode: String = ""
  private var hostPayload: String = ""
  private var hostPingCharacteristic: CBMutableCharacteristic?
  private var pendingHostResult: FlutterResult?
  private var hostTimeoutWorkItem: DispatchWorkItem?
  private var pendingNotifyPackets: [(Data, CBCentral)] = []
  private var hostStartGeneration = 0
  private var pendingHostGeneration = 0
  private var hasIssuedAddService = false
  private var hasIssuedStartAdvertising = false

  // Guest state
  private var centralManager: CBCentralManager?
  private var targetServiceUUID: CBUUID?
  private var connectedPeripheral: CBPeripheral?
  private var payloadCharacteristic: CBCharacteristic?
  private var pingCharacteristic: CBCharacteristic?
  private var receivedPayload: String?
  private var pingSamples: [[String: Int64]] = []
  private var currentRound = 0
  private var currentRoundT1: Int64?
  private var pendingJoinResult: FlutterResult?
  private var joinTimeoutWorkItem: DispatchWorkItem?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.ledstudio.app/ble_sync",
      binaryMessenger: messenger
    )
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  deinit {
    cleanup()
  }

  func cleanup() {
    stopHostInternal()
    stopJoinInternal(error: nil)
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    DispatchQueue.main.async { [weak self] in
      guard let self else {
        result(
          FlutterError(
            code: "ble_unavailable",
            message: "BLE handler released.",
            details: nil
          )
        )
        return
      }

      switch call.method {
      case "startHostAdvertising":
        self.handleStartHostAdvertising(arguments: call.arguments, result: result)

      case "updateHostPayload":
        guard let args = call.arguments as? [String: Any],
              let payload = args["payload"] as? String else {
          result(
            FlutterError(
              code: "ble_connection_failed",
              message: "Missing payload.",
              details: nil
            )
          )
          return
        }
        self.hostPayload = payload
        result(nil)

      case "stopHostAdvertising":
        self.stopHostInternal()
        result(nil)

      case "connectAndSampleBle":
        self.handleConnectAndSampleBle(arguments: call.arguments, result: result)

      case "cancelJoin":
        self.stopJoinInternal(
          error: FlutterError(
            code: "ble_connection_failed",
            message: "BLE join cancelled.",
            details: nil
          )
        )
        result(nil)

      case "getMonotonicClockMs":
        result(Self.monotonicMs())

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // MARK: Host Advertising

  private func handleStartHostAdvertising(arguments: Any?, result: @escaping FlutterResult) {
    guard let args = arguments as? [String: Any],
          let rawRoom = args["roomCode"] as? String,
          let payload = args["payload"] as? String else {
      result(
        FlutterError(
          code: "ble_connection_failed",
          message: "Missing roomCode or payload.",
          details: nil
        )
      )
      return
    }

    let roomCode = rawRoom.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    guard !roomCode.isEmpty else {
      result(
        FlutterError(
          code: "ble_connection_failed",
          message: "Room code cannot be empty.",
          details: nil
        )
      )
      return
    }

    stopHostInternal()

    hostStartGeneration += 1
    let expectedGeneration = hostStartGeneration
    pendingHostGeneration = expectedGeneration
    hostRoomCode = roomCode
    hostPayload = payload
    hostServiceUUID = Self.serviceUUID(for: roomCode)
    pendingHostResult = result

    let timeoutItem = DispatchWorkItem { [weak self] in
      guard let self,
            self.pendingHostResult != nil,
            self.hostStartGeneration == expectedGeneration else { return }
      let state = self.peripheralManager?.state ?? .unknown
      let code = state == .poweredOn ? "ble_connection_failed" : "ble_unavailable"
      self.completeHostResult(
        with: FlutterError(
          code: code,
          message: "Timed out starting BLE host advertising.",
          details: nil
        )
      )
      self.stopHostInternal()
    }
    hostTimeoutWorkItem = timeoutItem
    DispatchQueue.main.asyncAfter(deadline: .now() + 5.0, execute: timeoutItem)

    if peripheralManager == nil {
      peripheralManager = CBPeripheralManager(
        delegate: self,
        queue: .main,
        options: [CBPeripheralManagerOptionShowPowerAlertKey: false]
      )
    } else if let manager = peripheralManager {
      processPeripheralManagerState(manager)
    }
  }

  private func stopHostInternal() {
    hostStartGeneration += 1
    hostTimeoutWorkItem?.cancel()
    hostTimeoutWorkItem = nil
    pendingNotifyPackets.removeAll()
    hasIssuedAddService = false
    hasIssuedStartAdvertising = false

    if let manager = peripheralManager {
      if manager.isAdvertising {
        manager.stopAdvertising()
      }
      if manager.state == .poweredOn {
        manager.removeAllServices()
      }
    }
    hostPingCharacteristic = nil
    hostServiceUUID = nil

    if pendingHostResult != nil {
      completeHostResult(
        with: FlutterError(
          code: "ble_connection_failed",
          message: "Host advertising was stopped.",
          details: nil
        )
      )
    }
  }

  private func completeHostResult(with value: Any?) {
    hostTimeoutWorkItem?.cancel()
    hostTimeoutWorkItem = nil
    guard let callback = pendingHostResult else { return }
    pendingHostResult = nil
    callback(value)
  }

  private func processPeripheralManagerState(_ peripheral: CBPeripheralManager) {
    guard pendingHostResult != nil, pendingHostGeneration == hostStartGeneration else { return }

    switch peripheral.state {
    case .poweredOn:
      guard let serviceUUID = hostServiceUUID else { return }
      peripheral.stopAdvertising()
      peripheral.removeAllServices()

      let payloadChar = CBMutableCharacteristic(
        type: Self.payloadCharacteristicUUID,
        properties: [.read],
        value: nil,
        permissions: [.readable]
      )
      let pingChar = CBMutableCharacteristic(
        type: Self.pingCharacteristicUUID,
        properties: [.write, .notify],
        value: nil,
        permissions: [.writeable]
      )
      let service = CBMutableService(type: serviceUUID, primary: true)
      service.characteristics = [payloadChar, pingChar]

      hostPingCharacteristic = pingChar
      hasIssuedAddService = true
      hasIssuedStartAdvertising = false
      peripheral.add(service)

    case .unauthorized, .unsupported, .poweredOff:
      completeHostResult(
        with: FlutterError(
          code: "ble_unavailable",
          message: "Bluetooth Low Energy is unavailable (\(peripheral.state.rawValue)).",
          details: nil
        )
      )

    case .unknown, .resetting:
      break

    @unknown default:
      completeHostResult(
        with: FlutterError(
          code: "ble_unavailable",
          message: "Bluetooth Low Energy is in an unknown state.",
          details: nil
        )
      )
    }
  }

  func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
    processPeripheralManagerState(peripheral)
  }

  func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
    let expectedGeneration = pendingHostGeneration
    guard pendingHostResult != nil,
          expectedGeneration == hostStartGeneration,
          hasIssuedAddService,
          service.uuid == hostServiceUUID else {
      return
    }
    hasIssuedAddService = false
    if let error {
      completeHostResult(
        with: FlutterError(
          code: "ble_connection_failed",
          message: "Failed to register GATT service: \(error.localizedDescription)",
          details: nil
        )
      )
      return
    }
    guard let serviceUUID = hostServiceUUID else { return }
    hasIssuedStartAdvertising = true
    peripheral.startAdvertising([
      CBAdvertisementDataServiceUUIDsKey: [serviceUUID],
      CBAdvertisementDataLocalNameKey: "LED-\(hostRoomCode)",
    ])
  }

  func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
    let expectedGeneration = pendingHostGeneration
    guard pendingHostResult != nil,
          expectedGeneration == hostStartGeneration,
          hasIssuedStartAdvertising else {
      return
    }
    hasIssuedStartAdvertising = false
    if let error {
      completeHostResult(
        with: FlutterError(
          code: "ble_connection_failed",
          message: "Failed to start BLE advertising: \(error.localizedDescription)",
          details: nil
        )
      )
      return
    }
    completeHostResult(with: nil)
  }

  func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
    guard request.characteristic.uuid == Self.payloadCharacteristicUUID else {
      peripheral.respond(to: request, withResult: .attributeNotFound)
      return
    }
    let data = Data(hostPayload.utf8)
    guard request.offset <= data.count else {
      peripheral.respond(to: request, withResult: .invalidOffset)
      return
    }
    request.value = data.subdata(in: request.offset..<data.count)
    peripheral.respond(to: request, withResult: .success)
  }

  func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
    for request in requests {
      guard request.characteristic.uuid == Self.pingCharacteristicUUID else {
        peripheral.respond(to: request, withResult: .attributeNotFound)
        return
      }
      let t2 = Self.monotonicMs()
      let roundByte: UInt8 = request.value?.first ?? 0
      peripheral.respond(to: request, withResult: .success)

      guard let pingChar = hostPingCharacteristic else { continue }
      let t3 = Self.monotonicMs()
      var packet = Data([roundByte])
      packet.append(Self.bigEndianBytes(t2))
      packet.append(Self.bigEndianBytes(t3))

      let sent = peripheral.updateValue(
        packet,
        for: pingChar,
        onSubscribedCentrals: [request.central]
      )
      if !sent {
        pendingNotifyPackets.append((packet, request.central))
      }
    }
  }

  func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {
    guard let pingChar = hostPingCharacteristic else {
      pendingNotifyPackets.removeAll()
      return
    }
    while !pendingNotifyPackets.isEmpty {
      let (packet, central) = pendingNotifyPackets[0]
      let sent = peripheral.updateValue(packet, for: pingChar, onSubscribedCentrals: [central])
      if sent {
        pendingNotifyPackets.removeFirst()
      } else {
        break
      }
    }
  }

  // MARK: Guest Scanning & Sampling

  private func handleConnectAndSampleBle(arguments: Any?, result: @escaping FlutterResult) {
    guard let args = arguments as? [String: Any],
          let rawRoom = args["roomCode"] as? String else {
      result(
        FlutterError(
          code: "ble_connection_failed",
          message: "Missing roomCode argument.",
          details: nil
        )
      )
      return
    }

    let roomCode = rawRoom.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    guard !roomCode.isEmpty else {
      result(
        FlutterError(
          code: "ble_connection_failed",
          message: "Room code cannot be empty.",
          details: nil
        )
      )
      return
    }

    stopJoinInternal(
      error: FlutterError(
        code: "ble_connection_failed",
        message: "Superseded by a newer BLE sync request.",
        details: nil
      )
    )

    targetServiceUUID = Self.serviceUUID(for: roomCode)
    receivedPayload = nil
    pingSamples.removeAll()
    currentRound = 0
    currentRoundT1 = nil
    pendingJoinResult = result

    let timeoutItem = DispatchWorkItem { [weak self] in
      guard let self, self.pendingJoinResult != nil else { return }
      let state = self.centralManager?.state ?? .unknown
      let code = state == .poweredOn ? "ble_connection_failed" : "ble_unavailable"
      self.stopJoinInternal(
        error: FlutterError(
          code: code,
          message: "Timed out connecting or sampling BLE host.",
          details: nil
        )
      )
    }
    joinTimeoutWorkItem = timeoutItem
    DispatchQueue.main.asyncAfter(deadline: .now() + 12.0, execute: timeoutItem)

    if centralManager == nil {
      centralManager = CBCentralManager(
        delegate: self,
        queue: .main,
        options: [CBCentralManagerOptionShowPowerAlertKey: false]
      )
    } else if let manager = centralManager {
      processCentralManagerState(manager)
    }
  }

  private func stopJoinInternal(error: FlutterError?) {
    joinTimeoutWorkItem?.cancel()
    joinTimeoutWorkItem = nil

    if let manager = centralManager {
      if manager.isScanning {
        manager.stopScan()
      }
      if let peripheral = connectedPeripheral {
        manager.cancelPeripheralConnection(peripheral)
      }
    }

    connectedPeripheral?.delegate = nil
    connectedPeripheral = nil
    payloadCharacteristic = nil
    pingCharacteristic = nil
    targetServiceUUID = nil
    receivedPayload = nil
    pingSamples.removeAll()
    currentRound = 0
    currentRoundT1 = nil

    if let callback = pendingJoinResult {
      pendingJoinResult = nil
      if let error {
        callback(error)
      }
    }
  }

  private func completeJoinSuccess() {
    guard let payload = receivedPayload else {
      stopJoinInternal(
        error: FlutterError(
          code: "ble_connection_failed",
          message: "Missing host payload.",
          details: nil
        )
      )
      return
    }
    let samples = pingSamples
    let callback = pendingJoinResult
    pendingJoinResult = nil
    stopJoinInternal(error: nil)
    callback?([
      "payload": payload,
      "samples": samples,
    ])
  }

  private func processCentralManagerState(_ central: CBCentralManager) {
    guard pendingJoinResult != nil else { return }

    switch central.state {
    case .poweredOn:
      guard let serviceUUID = targetServiceUUID else { return }
      central.scanForPeripherals(
        withServices: [serviceUUID],
        options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
      )

    case .unauthorized, .unsupported, .poweredOff:
      stopJoinInternal(
        error: FlutterError(
          code: "ble_unavailable",
          message: "Bluetooth Low Energy is unavailable (\(central.state.rawValue)).",
          details: nil
        )
      )

    case .unknown, .resetting:
      break

    @unknown default:
      stopJoinInternal(
        error: FlutterError(
          code: "ble_unavailable",
          message: "Bluetooth Low Energy is in an unknown state.",
          details: nil
        )
      )
    }
  }

  func centralManagerDidUpdateState(_ central: CBCentralManager) {
    processCentralManagerState(central)
  }

  func centralManager(
    _ central: CBCentralManager,
    didDiscover peripheral: CBPeripheral,
    advertisementData: [String: Any],
    rssi RSSI: NSNumber
  ) {
    guard pendingJoinResult != nil, connectedPeripheral == nil else { return }
    central.stopScan()
    connectedPeripheral = peripheral
    peripheral.delegate = self
    central.connect(peripheral, options: nil)
  }

  func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
    guard pendingJoinResult != nil, let serviceUUID = targetServiceUUID else { return }
    peripheral.discoverServices([serviceUUID])
  }

  func centralManager(
    _ central: CBCentralManager,
    didFailToConnect peripheral: CBPeripheral,
    error: Error?
  ) {
    guard pendingJoinResult != nil else { return }
    stopJoinInternal(
      error: FlutterError(
        code: "ble_connection_failed",
        message: "Failed to connect to BLE host: \(error?.localizedDescription ?? "unknown")",
        details: nil
      )
    )
  }

  func centralManager(
    _ central: CBCentralManager,
    didDisconnectPeripheral peripheral: CBPeripheral,
    error: Error?
  ) {
    guard pendingJoinResult != nil else { return }
    stopJoinInternal(
      error: FlutterError(
        code: "ble_connection_failed",
        message: "Disconnected from BLE host before sampling completed.",
        details: nil
      )
    )
  }

  func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
    guard pendingJoinResult != nil else { return }
    if let error {
      stopJoinInternal(
        error: FlutterError(
          code: "ble_connection_failed",
          message: "Service discovery failed: \(error.localizedDescription)",
          details: nil
        )
      )
      return
    }
    guard let serviceUUID = targetServiceUUID,
          let service = peripheral.services?.first(where: { $0.uuid == serviceUUID }) else {
      stopJoinInternal(
        error: FlutterError(
          code: "ble_connection_failed",
          message: "Crowd-Sync GATT service not found on host.",
          details: nil
        )
      )
      return
    }
    peripheral.discoverCharacteristics(
      [Self.payloadCharacteristicUUID, Self.pingCharacteristicUUID],
      for: service
    )
  }

  func peripheral(
    _ peripheral: CBPeripheral,
    didDiscoverCharacteristicsFor service: CBService,
    error: Error?
  ) {
    guard pendingJoinResult != nil else { return }
    if let error {
      stopJoinInternal(
        error: FlutterError(
          code: "ble_connection_failed",
          message: "Characteristic discovery failed: \(error.localizedDescription)",
          details: nil
        )
      )
      return
    }

    let chars = service.characteristics ?? []
    payloadCharacteristic = chars.first(where: { $0.uuid == Self.payloadCharacteristicUUID })
    pingCharacteristic = chars.first(where: { $0.uuid == Self.pingCharacteristicUUID })

    guard let payloadChar = payloadCharacteristic, pingCharacteristic != nil else {
      stopJoinInternal(
        error: FlutterError(
          code: "ble_connection_failed",
          message: "Required Crowd-Sync GATT characteristics are missing.",
          details: nil
        )
      )
      return
    }

    peripheral.readValue(for: payloadChar)
  }

  func peripheral(
    _ peripheral: CBPeripheral,
    didUpdateValueFor characteristic: CBCharacteristic,
    error: Error?
  ) {
    guard pendingJoinResult != nil else { return }
    if let error {
      stopJoinInternal(
        error: FlutterError(
          code: "ble_connection_failed",
          message: "GATT value read/notify failed: \(error.localizedDescription)",
          details: nil
        )
      )
      return
    }

    if characteristic.uuid == Self.payloadCharacteristicUUID {
      guard let data = characteristic.value,
            let decoded = String(data: data, encoding: .utf8),
            !decoded.isEmpty else {
        stopJoinInternal(
          error: FlutterError(
            code: "ble_connection_failed",
            message: "Invalid host payload received over BLE.",
            details: nil
          )
        )
        return
      }
      receivedPayload = decoded
      if let pingChar = pingCharacteristic {
        peripheral.setNotifyValue(true, for: pingChar)
      }
      return
    }

    if characteristic.uuid == Self.pingCharacteristicUUID {
      let t4 = Self.monotonicMs()
      guard let data = characteristic.value,
            data.count >= 17,
            let t1 = currentRoundT1 else {
        return
      }

      let roundByte = data[data.startIndex]
      guard roundByte == UInt8(currentRound) else { return }

      let t2Start = data.startIndex + 1
      let t3Start = data.startIndex + 9
      let t2 = Self.int64FromBigEndian(data[t2Start..<(t2Start + 8)])
      let t3 = Self.int64FromBigEndian(data[t3Start..<(t3Start + 8)])

      pingSamples.append([
        "t1": t1,
        "t2": t2,
        "t3": t3,
        "t4": t4,
      ])
      currentRoundT1 = nil

      if pingSamples.count >= Self.targetPingRounds {
        completeJoinSuccess()
      } else {
        currentRound += 1
        sendPingRound(currentRound, on: peripheral)
      }
    }
  }

  func peripheral(
    _ peripheral: CBPeripheral,
    didUpdateNotificationStateFor characteristic: CBCharacteristic,
    error: Error?
  ) {
    guard pendingJoinResult != nil,
          characteristic.uuid == Self.pingCharacteristicUUID else {
      return
    }
    if let error {
      stopJoinInternal(
        error: FlutterError(
          code: "ble_connection_failed",
          message: "Failed to subscribe to BLE ping notifications: \(error.localizedDescription)",
          details: nil
        )
      )
      return
    }
    guard characteristic.isNotifying else {
      stopJoinInternal(
        error: FlutterError(
          code: "ble_connection_failed",
          message: "BLE ping notification subscription was rejected.",
          details: nil
        )
      )
      return
    }
    currentRound = 0
    sendPingRound(0, on: peripheral)
  }

  func peripheral(
    _ peripheral: CBPeripheral,
    didWriteValueFor characteristic: CBCharacteristic,
    error: Error?
  ) {
    guard pendingJoinResult != nil,
          characteristic.uuid == Self.pingCharacteristicUUID else {
      return
    }
    if let error {
      stopJoinInternal(
        error: FlutterError(
          code: "ble_connection_failed",
          message: "Failed writing BLE ping round: \(error.localizedDescription)",
          details: nil
        )
      )
    }
  }

  private func sendPingRound(_ round: Int, on peripheral: CBPeripheral) {
    guard let pingChar = pingCharacteristic else { return }
    currentRoundT1 = Self.monotonicMs()
    peripheral.writeValue(Data([UInt8(round & 0xFF)]), for: pingChar, type: .withResponse)
  }

  // MARK: Helpers

  private static func monotonicMs() -> Int64 {
    Int64(DispatchTime.now().uptimeNanoseconds / 1_000_000)
  }

  private static func bigEndianBytes(_ value: Int64) -> Data {
    var big = value.bigEndian
    return Data(bytes: &big, count: MemoryLayout<Int64>.size)
  }

  private static func int64FromBigEndian(_ slice: Data.SubSequence) -> Int64 {
    var value: Int64 = 0
    for byte in slice {
      value = (value << 8) | Int64(byte)
    }
    return value
  }

  private static func serviceUUID(for roomCode: String) -> CBUUID {
    let normalized = Array(roomCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().utf8)
    let high = fnv1a64(normalized, offsetBasis: 0xCBF2_9CE4_8422_2325)
    let low = fnv1a64(normalized + [0x5A, 0xA5], offsetBasis: 0x1000_0000_01B3_55AA)

    var bytes = [UInt8]()
    bytes.reserveCapacity(16)
    for shift in stride(from: 56, through: 0, by: -8) {
      bytes.append(UInt8((high >> shift) & 0xFF))
    }
    for shift in stride(from: 56, through: 0, by: -8) {
      bytes.append(UInt8((low >> shift) & 0xFF))
    }
    // RFC 4122 version 4 / variant 1 bit layout
    bytes[6] = (bytes[6] & 0x0F) | 0x40
    bytes[8] = (bytes[8] & 0x3F) | 0x80

    let hex = bytes.map { String(format: "%02X", $0) }
    let uuidString =
      "\(hex[0...3].joined())-\(hex[4...5].joined())-\(hex[6...7].joined())-\(hex[8...9].joined())-\(hex[10...15].joined())"
    return CBUUID(string: uuidString)
  }

  private static func fnv1a64(_ bytes: [UInt8], offsetBasis: UInt64) -> UInt64 {
    var hash = offsetBasis
    let prime: UInt64 = 0x0000_0100_0000_01B3
    for byte in bytes {
      hash ^= UInt64(byte)
      hash = hash &* prime
    }
    return hash
  }
}

// MARK: - 4. Video Export Handler

private final class VideoExportHandler {
  private final class ExportSession {
    let id: String
    let width: Int
    let height: Int
    let fps: Int
    let partURL: URL
    let finalURL: URL
    let writer: AVAssetWriter
    let input: AVAssetWriterInput
    let adaptor: AVAssetWriterInputPixelBufferAdaptor
    var frameIndex: Int64 = 0

    private let cancelLock = NSLock()
    private var _isCancelled = false

    var isCancelled: Bool {
      cancelLock.lock()
      defer { cancelLock.unlock() }
      return _isCancelled
    }

    func markCancelled() {
      cancelLock.lock()
      _isCancelled = true
      cancelLock.unlock()
    }

    init(
      id: String,
      width: Int,
      height: Int,
      fps: Int,
      partURL: URL,
      finalURL: URL,
      writer: AVAssetWriter,
      input: AVAssetWriterInput,
      adaptor: AVAssetWriterInputPixelBufferAdaptor
    ) {
      self.id = id
      self.width = width
      self.height = height
      self.fps = fps
      self.partURL = partURL
      self.finalURL = finalURL
      self.writer = writer
      self.input = input
      self.adaptor = adaptor
    }
  }

  private static let minimumRequiredFreeBytes: Int64 = 50 * 1024 * 1024

  private let channel: FlutterMethodChannel
  private let exportQueue = DispatchQueue(label: "com.ledstudio.app.video_export", qos: .userInitiated)
  private let sessionsLock = NSLock()
  private var sessions: [String: ExportSession] = [:]
  private var cancelledSessionIds: Set<String> = []

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.ledstudio.app/video_export",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  deinit {
    cleanup()
  }

  func cleanup() {
    sessionsLock.lock()
    let activeSessions = Array(sessions.values)
    sessions.removeAll()
    sessionsLock.unlock()

    for session in activeSessions {
      session.markCancelled()
    }

    exportQueue.async {
      for session in activeSessions {
        session.writer.cancelWriting()
        try? FileManager.default.removeItem(at: session.partURL)
      }
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "beginSession":
      handleBeginSession(arguments: call.arguments, result: result)

    case "appendRgbaFrame":
      handleAppendRgbaFrame(arguments: call.arguments, result: result)

    case "finishSession":
      handleFinishSession(arguments: call.arguments, result: result)

    case "cancelSession":
      handleCancelSession(arguments: call.arguments, result: result)

    case "shareVideoFile":
      handleShareVideoFile(arguments: call.arguments, result: result)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func handleBeginSession(arguments: Any?, result: @escaping FlutterResult) {
    guard let args = arguments as? [String: Any],
          let width = args["width"] as? Int,
          let height = args["height"] as? Int,
          let fps = args["fps"] as? Int,
          let outputFileName = args["outputFileName"] as? String,
          width > 0,
          height > 0,
          fps > 0,
          !outputFileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      result(
        FlutterError(
          code: "encoder_unavailable",
          message: "Invalid beginSession arguments.",
          details: nil
        )
      )
      return
    }

    exportQueue.async { [weak self] in
      guard let self else {
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "encoder_unavailable",
              message: "Video export handler released.",
              details: nil
            )
          )
        }
        return
      }

      if !self.hasSufficientStorage() {
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "storage_insufficient",
              message: "Insufficient free disk space to start MP4 export.",
              details: nil
            )
          )
        }
        return
      }

      let exportsDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        .appendingPathComponent("exports", isDirectory: true)
      do {
        try FileManager.default.createDirectory(
          at: exportsDir,
          withIntermediateDirectories: true,
          attributes: nil
        )
      } catch {
        DispatchQueue.main.async {
          result(self.mapFileSystemError(error, defaultMessage: "Failed to create export directory."))
        }
        return
      }
      self.pruneStaleExportFiles(in: exportsDir)

      let sanitizedMp4Name = Self.sanitizeFileName(outputFileName)
      let partURL = exportsDir.appendingPathComponent("\(sanitizedMp4Name).part")
      let finalURL = exportsDir.appendingPathComponent(sanitizedMp4Name)

      try? FileManager.default.removeItem(at: partURL)

      let writer: AVAssetWriter
      do {
        writer = try AVAssetWriter(outputURL: partURL, fileType: .mp4)
      } catch {
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "encoder_unavailable",
              message: "Failed to initialize AVAssetWriter: \(error.localizedDescription)",
              details: nil
            )
          )
        }
        return
      }

      let estimatedBitrate = max(2_500_000, width * height * 3)
      let videoSettings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: width,
        AVVideoHeightKey: height,
        AVVideoCompressionPropertiesKey: [
          AVVideoAverageBitRateKey: estimatedBitrate,
          AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
        ],
      ]

      let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
      input.expectsMediaDataInRealTime = false

      let sourceAttributes: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
        kCVPixelBufferIOSurfacePropertiesKey as String: [:],
      ]

      let adaptor = AVAssetWriterInputPixelBufferAdaptor(
        assetWriterInput: input,
        sourcePixelBufferAttributes: sourceAttributes
      )

      guard writer.canAdd(input) else {
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "encoder_unavailable",
              message: "Cannot attach H.264 video input to AVAssetWriter.",
              details: nil
            )
          )
        }
        return
      }
      writer.add(input)

      guard writer.startWriting() else {
        let error = writer.error
        try? FileManager.default.removeItem(at: partURL)
        DispatchQueue.main.async {
          result(self.mapWriterError(error, defaultMessage: "Failed to start AVAssetWriter."))
        }
        return
      }

      writer.startSession(atSourceTime: .zero)

      let sessionId = UUID().uuidString
      let session = ExportSession(
        id: sessionId,
        width: width,
        height: height,
        fps: fps,
        partURL: partURL,
        finalURL: finalURL,
        writer: writer,
        input: input,
        adaptor: adaptor
      )

      self.sessionsLock.lock()
      self.sessions[sessionId] = session
      self.sessionsLock.unlock()

      DispatchQueue.main.async {
        result(sessionId)
      }
    }
  }

  private func handleAppendRgbaFrame(arguments: Any?, result: @escaping FlutterResult) {
    guard let args = arguments as? [String: Any],
          let sessionId = args["sessionId"] as? String,
          let typedBytes = args["rgbaBytes"] as? FlutterStandardTypedData else {
      result(
        FlutterError(
          code: "encoder_unavailable",
          message: "Invalid appendRgbaFrame arguments.",
          details: nil
        )
      )
      return
    }

    let lookup = resolveSession(sessionId: sessionId)
    guard let session = lookup.session else {
      result(lookup.error!)
      return
    }

    let expectedByteCount = session.width * session.height * 4
    let rgbaData = typedBytes.data
    guard rgbaData.count == expectedByteCount else {
      result(
        FlutterError(
          code: "encoder_unavailable",
          message: "RGBA buffer size mismatch: expected \(expectedByteCount), got \(rgbaData.count).",
          details: nil
        )
      )
      return
    }

    exportQueue.async { [weak self] in
      guard let self else { return }

      if session.isCancelled {
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "cancelled",
              message: "Export session was cancelled.",
              details: nil
            )
          )
        }
        return
      }

      let deadline = Date().addingTimeInterval(5.0)
      while !session.input.isReadyForMoreMediaData {
        if session.isCancelled {
          DispatchQueue.main.async {
            result(
              FlutterError(
                code: "cancelled",
                message: "Export session was cancelled.",
                details: nil
              )
            )
          }
          return
        }
        if session.writer.status != .writing || Date() >= deadline {
          let err = session.writer.error
          DispatchQueue.main.async {
            result(self.mapWriterError(err, defaultMessage: "Video encoder timed out waiting for input readiness."))
          }
          return
        }
        Thread.sleep(forTimeInterval: 0.005)
      }

      var pixelBufferOut: CVPixelBuffer?
      if let pool = session.adaptor.pixelBufferPool {
        CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBufferOut)
      }
      if pixelBufferOut == nil {
        let attrs = [kCVPixelBufferIOSurfacePropertiesKey as String: [:]] as CFDictionary
        CVPixelBufferCreate(
          kCFAllocatorDefault,
          session.width,
          session.height,
          kCVPixelFormatType_32BGRA,
          attrs,
          &pixelBufferOut
        )
      }

      guard let pixelBuffer = pixelBufferOut else {
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "encoder_unavailable",
              message: "Unable to allocate CVPixelBuffer.",
              details: nil
            )
          )
        }
        return
      }

      CVPixelBufferLockBaseAddress(pixelBuffer, [])
      if let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) {
        let dstBytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let srcBytesPerRow = session.width * 4
        let permuteMap: [UInt8] = [2, 1, 0, 3]

        rgbaData.withUnsafeBytes { rawBuffer in
          guard let srcBase = rawBuffer.baseAddress else { return }
          var srcBuffer = vImage_Buffer(
            data: UnsafeMutableRawPointer(mutating: srcBase),
            height: vImagePixelCount(session.height),
            width: vImagePixelCount(session.width),
            rowBytes: srcBytesPerRow
          )
          var dstBuffer = vImage_Buffer(
            data: baseAddress,
            height: vImagePixelCount(session.height),
            width: vImagePixelCount(session.width),
            rowBytes: dstBytesPerRow
          )
          _ = vImagePermuteChannels_ARGB8888(
            &srcBuffer,
            &dstBuffer,
            permuteMap,
            vImage_Flags(kvImageNoFlags)
          )
        }
      }
      CVPixelBufferUnlockBaseAddress(pixelBuffer, [])

      let presentationTime = CMTime(
        value: session.frameIndex,
        timescale: Int32(session.fps)
      )
      let appended = session.adaptor.append(pixelBuffer, withPresentationTime: presentationTime)
      if appended {
        session.frameIndex += 1
        DispatchQueue.main.async {
          result(nil)
        }
      } else {
        let err = session.writer.error
        DispatchQueue.main.async {
          result(
            session.isCancelled
              ? FlutterError(code: "cancelled", message: "Export session was cancelled.", details: nil)
              : self.mapWriterError(err, defaultMessage: "Failed to append video frame.")
          )
        }
      }
    }
  }

  private func handleFinishSession(arguments: Any?, result: @escaping FlutterResult) {
    guard let args = arguments as? [String: Any],
          let sessionId = args["sessionId"] as? String else {
      result(
        FlutterError(
          code: "encoder_unavailable",
          message: "Missing sessionId.",
          details: nil
        )
      )
      return
    }

    let lookup = resolveSession(sessionId: sessionId)
    guard let session = lookup.session else {
      result(lookup.error!)
      return
    }

    exportQueue.async { [weak self] in
      guard let self else { return }

      if session.isCancelled {
        try? FileManager.default.removeItem(at: session.partURL)
        self.removeSession(sessionId: sessionId, markCancelled: true)
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "cancelled",
              message: "Export session was cancelled.",
              details: nil
            )
          )
        }
        return
      }

      session.input.markAsFinished()

      let semaphore = DispatchSemaphore(value: 0)
      session.writer.finishWriting {
        semaphore.signal()
      }
      semaphore.wait()

      self.removeSession(sessionId: sessionId, markCancelled: session.isCancelled)

      if session.isCancelled || session.writer.status == .cancelled {
        try? FileManager.default.removeItem(at: session.partURL)
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "cancelled",
              message: "Export session was cancelled.",
              details: nil
            )
          )
        }
        return
      }

      guard session.writer.status == .completed else {
        let writerError = session.writer.error
        try? FileManager.default.removeItem(at: session.partURL)
        DispatchQueue.main.async {
          result(self.mapWriterError(writerError, defaultMessage: "Failed to finalize MP4 file."))
        }
        return
      }

      do {
        if FileManager.default.fileExists(atPath: session.finalURL.path) {
          try FileManager.default.removeItem(at: session.finalURL)
        }
        try FileManager.default.moveItem(at: session.partURL, to: session.finalURL)
        DispatchQueue.main.async {
          result(session.finalURL.path)
        }
      } catch {
        try? FileManager.default.removeItem(at: session.partURL)
        DispatchQueue.main.async {
          result(self.mapFileSystemError(error, defaultMessage: "Failed to move finalized MP4."))
        }
      }
    }
  }

  private func handleCancelSession(arguments: Any?, result: @escaping FlutterResult) {
    guard let args = arguments as? [String: Any],
          let sessionId = args["sessionId"] as? String else {
      result(nil)
      return
    }

    sessionsLock.lock()
    let session = sessions.removeValue(forKey: sessionId)
    cancelledSessionIds.insert(sessionId)
    sessionsLock.unlock()

    guard let session else {
      result(nil)
      return
    }

    session.markCancelled()
    exportQueue.async {
      session.writer.cancelWriting()
      try? FileManager.default.removeItem(at: session.partURL)
      DispatchQueue.main.async {
        result(nil)
      }
    }
  }

  private func handleShareVideoFile(arguments: Any?, result: @escaping FlutterResult) {
    guard let args = arguments as? [String: Any],
          let filePath = args["filePath"] as? String,
          !filePath.isEmpty,
          FileManager.default.fileExists(atPath: filePath) else {
      result(
        FlutterError(
          code: "encoder_unavailable",
          message: "Exported video file does not exist.",
          details: nil
        )
      )
      return
    }

    DispatchQueue.main.async {
      guard let presenter = Self.topViewController() else {
        result(
          FlutterError(
            code: "encoder_unavailable",
            message: "Unable to locate active view controller for share sheet.",
            details: nil
          )
        )
        return
      }

      let fileURL = URL(fileURLWithPath: filePath)
      let activityController = UIActivityViewController(
        activityItems: [fileURL],
        applicationActivities: nil
      )

      if let popover = activityController.popoverPresentationController {
        popover.sourceView = presenter.view
        popover.sourceRect = CGRect(
          x: presenter.view.bounds.midX,
          y: presenter.view.bounds.midY,
          width: 1,
          height: 1
        )
        popover.permittedArrowDirections = []
      }

      presenter.present(activityController, animated: true) {
        result(nil)
      }
    }
  }

  private func resolveSession(sessionId: String) -> (session: ExportSession?, error: FlutterError?) {
    sessionsLock.lock()
    defer { sessionsLock.unlock() }
    if let session = sessions[sessionId] {
      return (session, nil)
    }
    if cancelledSessionIds.contains(sessionId) {
      return (
        nil,
        FlutterError(
          code: "cancelled",
          message: "Export session was cancelled.",
          details: nil
        )
      )
    }
    return (
      nil,
      FlutterError(
        code: "encoder_unavailable",
        message: "Unknown or closed export session.",
        details: nil
      )
    )
  }

  private func removeSession(sessionId: String, markCancelled: Bool) {
    sessionsLock.lock()
    sessions.removeValue(forKey: sessionId)
    if markCancelled {
      cancelledSessionIds.insert(sessionId)
    }
    sessionsLock.unlock()
  }

  private func pruneStaleExportFiles(in exportsDir: URL) {
    let cutoffDate = Date().addingTimeInterval(-24 * 60 * 60)
    guard let fileURLs = try? FileManager.default.contentsOfDirectory(
      at: exportsDir,
      includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
      options: []
    ) else {
      return
    }
    for fileURL in fileURLs {
      guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey]),
            values.isRegularFile == true,
            let modifiedAt = values.contentModificationDate,
            modifiedAt < cutoffDate else {
        continue
      }
      try? FileManager.default.removeItem(at: fileURL)
    }
  }

  private func hasSufficientStorage() -> Bool {
    let tempURL = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
    if let values = try? tempURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
       let available = values.volumeAvailableCapacityForImportantUsage {
      return available >= Self.minimumRequiredFreeBytes
    }
    if let attributes = try? FileManager.default.attributesOfFileSystem(forPath: NSTemporaryDirectory()),
       let freeSize = attributes[.systemFreeSize] as? NSNumber {
      return freeSize.int64Value >= Self.minimumRequiredFreeBytes
    }
    return true
  }

  private func mapWriterError(_ error: Error?, defaultMessage: String) -> FlutterError {
    if let nsError = error as NSError? {
      if nsError.domain == AVFoundationErrorDomain,
         nsError.code == AVError.Code.diskFull.rawValue {
        return FlutterError(
          code: "storage_insufficient",
          message: "Device storage ran out during MP4 export.",
          details: nil
        )
      }
      if isOutOfSpaceError(nsError) {
        return FlutterError(
          code: "storage_insufficient",
          message: "Device storage ran out during MP4 export.",
          details: nil
        )
      }
      return FlutterError(
        code: "encoder_unavailable",
        message: nsError.localizedDescription,
        details: nil
      )
    }
    return FlutterError(
      code: "encoder_unavailable",
      message: defaultMessage,
      details: nil
    )
  }

  private func mapFileSystemError(_ error: Error, defaultMessage: String) -> FlutterError {
    let nsError = error as NSError
    if isOutOfSpaceError(nsError) {
      return FlutterError(
        code: "storage_insufficient",
        message: "Insufficient storage space.",
        details: nil
      )
    }
    return FlutterError(
      code: "encoder_unavailable",
      message: "\(defaultMessage) \(nsError.localizedDescription)",
      details: nil
    )
  }

  private func isOutOfSpaceError(_ error: NSError) -> Bool {
    if error.domain == NSCocoaErrorDomain && error.code == NSFileWriteOutOfSpaceError {
      return true
    }
    if error.domain == NSPOSIXErrorDomain && error.code == Int(ENOSPC) {
      return true
    }
    if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError {
      return isOutOfSpaceError(underlying)
    }
    return false
  }

  private static func sanitizeFileName(_ raw: String) -> String {
    let lastComponent = URL(fileURLWithPath: raw).lastPathComponent
    var base = lastComponent
    if base.lowercased().hasSuffix(".part") {
      base = String(base.dropLast(5))
    }
    if base.lowercased().hasSuffix(".mp4") {
      base = String(base.dropLast(4))
    }

    let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
    var sanitized = String(
      base.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
    )
    sanitized = sanitized.replacingOccurrences(of: "..", with: "_")
    while sanitized.hasPrefix(".") {
      sanitized.removeFirst()
    }
    if sanitized.isEmpty {
      sanitized = "led_banner_export"
    }
    return "\(sanitized).mp4"
  }

  private static func topViewController() -> UIViewController? {
    let root: UIViewController?
    if #available(iOS 13.0, *) {
      root = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap { $0.windows }
        .first(where: { $0.isKeyWindow })?
        .rootViewController
        ?? UIApplication.shared.delegate?.window??.rootViewController
    } else {
      root = UIApplication.shared.keyWindow?.rootViewController
        ?? UIApplication.shared.delegate?.window??.rootViewController
    }

    var current = root
    while let presented = current?.presentedViewController {
      current = presented
    }
    return current
  }
}

// MARK: - 5. IAP Handler (StoreKit 2)

private final class IapHandler {
  private static let lifetimeProProductId = "com.ledstudio.app.lifetime_pro"
  private let channel: FlutterMethodChannel
  private var updatesTask: Task<Void, Never>?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.ledstudio.app/iap",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    if #available(iOS 15.0, *) {
      updatesTask = listenForTransactionUpdates()
    }
  }

  deinit {
    updatesTask?.cancel()
  }

  func cleanup() {
    updatesTask?.cancel()
    updatesTask = nil
  }

  @available(iOS 15.0, *)
  private func listenForTransactionUpdates() -> Task<Void, Never> {
    Task.detached {
      for await result in Transaction.updates {
        if Task.isCancelled { break }
        if let transaction = try? Self.checkVerified(result) {
          await transaction.finish()
        }
      }
    }
  }

  @available(iOS 15.0, *)
  private static func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
    switch result {
    case .unverified(_, let error):
      throw error
    case .verified(let safe):
      return safe
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "purchaseLifetimePro":
      if #available(iOS 15.0, *) {
        purchaseLifetimeProStoreKit2(result: result)
      } else {
        result(
          FlutterError(
            code: "unavailable",
            message: "StoreKit 2 requires iOS 15.0 or later.",
            details: nil
          )
        )
      }

    case "restorePurchases":
      if #available(iOS 15.0, *) {
        restorePurchasesStoreKit2(result: result)
      } else {
        result(
          FlutterError(
            code: "unavailable",
            message: "StoreKit 2 requires iOS 15.0 or later.",
            details: nil
          )
        )
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  @available(iOS 15.0, *)
  private func purchaseLifetimeProStoreKit2(result: @escaping FlutterResult) {
    Task {
      do {
        let products = try await Product.products(for: [Self.lifetimeProProductId])
        guard let product = products.first else {
          await MainActor.run {
            result(
              FlutterError(
                code: "unavailable",
                message: "Lifetime Pro product is unavailable in the App Store.",
                details: nil
              )
            )
          }
          return
        }

        let purchaseResult = try await product.purchase()
        switch purchaseResult {
        case .success(let verification):
          switch verification {
          case .verified(let transaction):
            await transaction.finish()
            await MainActor.run {
              result(true)
            }
          case .unverified(_, let verificationError):
            await MainActor.run {
              result(
                FlutterError(
                  code: "purchase_failed",
                  message: "Purchase verification failed: \(verificationError.localizedDescription)",
                  details: nil
                )
              )
            }
          }

        case .userCancelled:
          await MainActor.run {
            result(
              FlutterError(
                code: "cancelled",
                message: "Purchase cancelled by user.",
                details: nil
              )
            )
          }

        case .pending:
          await MainActor.run {
            result(false)
          }

        @unknown default:
          await MainActor.run {
            result(
              FlutterError(
                code: "purchase_failed",
                message: "Unknown purchase result.",
                details: nil
              )
            )
          }
        }
      } catch StoreKitError.userCancelled {
        await MainActor.run {
          result(
            FlutterError(
              code: "cancelled",
              message: "Purchase cancelled by user.",
              details: nil
            )
          )
        }
      } catch {
        await MainActor.run {
          result(
            FlutterError(
              code: "unavailable",
              message: "StoreKit purchase error: \(error.localizedDescription)",
              details: nil
            )
          )
        }
      }
    }
  }

  @available(iOS 15.0, *)
  private func restorePurchasesStoreKit2(result: @escaping FlutterResult) {
    Task {
      var syncError: Error?
      do {
        try await AppStore.sync()
      } catch StoreKitError.userCancelled {
        await MainActor.run {
          result(
            FlutterError(
              code: "cancelled",
              message: "Restore cancelled by user.",
              details: nil
            )
          )
        }
        return
      } catch {
        syncError = error
      }

      var hasLifetimePro = false
      for await verification in Transaction.currentEntitlements {
        if case .verified(let transaction) = verification,
           transaction.productID == Self.lifetimeProProductId,
           transaction.revocationDate == nil {
          hasLifetimePro = true
          break
        }
      }

      if hasLifetimePro {
        await MainActor.run {
          result(true)
        }
        return
      }

      if let syncError {
        await MainActor.run {
          result(
            FlutterError(
              code: "unavailable",
              message: "Unable to restore purchases: \(syncError.localizedDescription)",
              details: nil
            )
          )
        }
        return
      }

      await MainActor.run {
        result(false)
      }
    }
  }
}

// MARK: - 7. Camera QR Scanner Handler

private final class QrScannerHandler: NSObject,
  FlutterStreamHandler,
  AVCaptureMetadataOutputObjectsDelegate {

  private let methodChannel: FlutterMethodChannel
  private let eventChannel: FlutterEventChannel
  private let sessionQueue = DispatchQueue(label: "com.ledstudio.app.qr_scanner")

  private var eventSink: FlutterEventSink?
  private var captureSession: AVCaptureSession?
  private weak var previewController: QrScannerViewController?
  private var permissionGeneration = 0
  private var isScanning = false
  private var lastEmittedPayload: String?
  private var lastEmitTimestamp: CFAbsoluteTime = 0

  init(messenger: FlutterBinaryMessenger) {
    methodChannel = FlutterMethodChannel(
      name: "com.ledstudio.app/qr_scanner",
      binaryMessenger: messenger
    )
    eventChannel = FlutterEventChannel(
      name: "com.ledstudio.app/qr_scanner_stream",
      binaryMessenger: messenger
    )
    super.init()

    methodChannel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    eventChannel.setStreamHandler(self)
  }

  deinit {
    cleanup()
  }

  func cleanup() {
    if Thread.isMainThread {
      stopScannerOnMain()
    } else {
      DispatchQueue.main.async { [weak self] in
        self?.stopScannerOnMain()
      }
    }
  }

  func onListen(
    withArguments arguments: Any?,
    eventSink events: @escaping FlutterEventSink
  ) -> FlutterError? {
    DispatchQueue.main.async { [weak self] in
      self?.eventSink = events
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    DispatchQueue.main.async { [weak self] in
      self?.eventSink = nil
      self?.stopScannerOnMain()
    }
    return nil
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    DispatchQueue.main.async { [weak self] in
      guard let self else {
        result(
          FlutterError(
            code: "camera_unavailable",
            message: "QR scanner handler was released.",
            details: nil
          )
        )
        return
      }

      switch call.method {
      case "startQrScan":
        self.startQrScanOnMain(result: result)

      case "stopQrScan":
        self.stopScannerOnMain()
        result(nil)

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func startQrScanOnMain(result: @escaping FlutterResult) {
    permissionGeneration += 1
    let generation = permissionGeneration

    if isScanning {
      result(nil)
      return
    }

    let status = AVCaptureDevice.authorizationStatus(for: .video)
    if status == .restricted || status == .denied {
      result(
        FlutterError(
          code: "camera_permission_denied",
          message: "Camera permission was denied.",
          details: nil
        )
      )
      return
    }

    guard let device = AVCaptureDevice.default(
      .builtInWideAngleCamera,
      for: .video,
      position: .back
    ) else {
      result(
        FlutterError(
          code: "camera_unavailable",
          message: "No back-facing camera hardware is available.",
          details: nil
        )
      )
      return
    }

    switch status {
    case .authorized:
      beginCaptureOnMain(device: device, result: result)

    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
        DispatchQueue.main.async {
          guard let self else {
            result(
              FlutterError(
                code: "camera_unavailable",
                message: "QR scanner handler was released.",
                details: nil
              )
            )
            return
          }
          if generation != self.permissionGeneration {
            result(
              FlutterError(
                code: "camera_unavailable",
                message: "Camera scan request was cancelled.",
                details: nil
              )
            )
            return
          }
          if !granted {
            result(
              FlutterError(
                code: "camera_permission_denied",
                message: "Camera permission was denied.",
                details: nil
              )
            )
            return
          }
          self.beginCaptureOnMain(device: device, result: result)
        }
      }

    case .restricted, .denied:
      result(
        FlutterError(
          code: "camera_permission_denied",
          message: "Camera permission was denied.",
          details: nil
        )
      )

    @unknown default:
      result(
        FlutterError(
          code: "camera_unavailable",
          message: "Camera authorization status is unavailable.",
          details: nil
        )
      )
    }
  }

  private func beginCaptureOnMain(device: AVCaptureDevice, result: @escaping FlutterResult) {
    if isScanning {
      result(nil)
      return
    }

    guard let presenter = Self.topViewController() else {
      result(
        FlutterError(
          code: "camera_unavailable",
          message: "Unable to find an active view controller for QR scanning.",
          details: nil
        )
      )
      return
    }

    let session = AVCaptureSession()
    if session.canSetSessionPreset(.hd1280x720) {
      session.sessionPreset = .hd1280x720
    } else if session.canSetSessionPreset(.medium) {
      session.sessionPreset = .medium
    }

    let input: AVCaptureDeviceInput
    do {
      input = try AVCaptureDeviceInput(device: device)
    } catch {
      result(
        FlutterError(
          code: "camera_unavailable",
          message: "Unable to open camera input: \(error.localizedDescription)",
          details: nil
        )
      )
      return
    }

    guard session.canAddInput(input) else {
      result(
        FlutterError(
          code: "camera_unavailable",
          message: "Camera input cannot be attached to capture session.",
          details: nil
        )
      )
      return
    }
    session.addInput(input)

    let metadataOutput = AVCaptureMetadataOutput()
    guard session.canAddOutput(metadataOutput) else {
      result(
        FlutterError(
          code: "camera_unavailable",
          message: "QR metadata output cannot be attached to capture session.",
          details: nil
        )
      )
      return
    }
    session.addOutput(metadataOutput)
    metadataOutput.setMetadataObjectsDelegate(self, queue: sessionQueue)
    guard metadataOutput.availableMetadataObjectTypes.contains(.qr) else {
      result(
        FlutterError(
          code: "camera_unavailable",
          message: "QR metadata scanning is unavailable on this camera.",
          details: nil
        )
      )
      return
    }
    metadataOutput.metadataObjectTypes = [.qr]

    let modalVC = QrScannerViewController(session: session) { [weak self] in
      self?.stopScannerOnMain()
    }
    modalVC.modalPresentationStyle = .fullScreen

    captureSession = session
    previewController = modalVC
    isScanning = true
    lastEmittedPayload = nil
    lastEmitTimestamp = 0

    sessionQueue.async {
      session.startRunning()
    }
    presenter.present(modalVC, animated: true)
    result(nil)
  }

  func metadataOutput(
    _ output: AVCaptureMetadataOutput,
    didOutput metadataObjects: [AVMetadataObject],
    from connection: AVCaptureConnection
  ) {
    for object in metadataObjects {
      guard let readable = object as? AVMetadataMachineReadableCodeObject,
            readable.type == .qr,
            let payload = readable.stringValue,
            !payload.isEmpty else {
        continue
      }

      let now = CFAbsoluteTimeGetCurrent()
      if payload == lastEmittedPayload && (now - lastEmitTimestamp) < 0.05 {
        return
      }
      lastEmittedPayload = payload
      lastEmitTimestamp = now

      DispatchQueue.main.async { [weak self] in
        guard let self, self.isScanning else { return }
        self.eventSink?(payload)
      }
      return
    }
  }

  private func stopScannerOnMain() {
    permissionGeneration += 1
    isScanning = false
    lastEmittedPayload = nil
    lastEmitTimestamp = 0

    if let session = captureSession {
      captureSession = nil
      sessionQueue.async {
        if session.isRunning {
          session.stopRunning()
        }
      }
    }

    if let vc = previewController {
      previewController = nil
      if vc.presentingViewController != nil {
        vc.dismiss(animated: true)
      }
    }
  }

  private static func topViewController() -> UIViewController? {
    let root: UIViewController?
    if #available(iOS 13.0, *) {
      root = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap { $0.windows }
        .first(where: { $0.isKeyWindow })?
        .rootViewController
        ?? UIApplication.shared.delegate?.window??.rootViewController
    } else {
      root = UIApplication.shared.keyWindow?.rootViewController
        ?? UIApplication.shared.delegate?.window??.rootViewController
    }

    var current = root
    while let presented = current?.presentedViewController {
      current = presented
    }
    return current
  }
}

private final class QrScannerViewController: UIViewController {
  private let session: AVCaptureSession
  private let onCancel: () -> Void
  private var previewLayer: AVCaptureVideoPreviewLayer?

  init(session: AVCaptureSession, onCancel: @escaping () -> Void) {
    self.session = session
    self.onCancel = onCancel
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override var prefersStatusBarHidden: Bool { true }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .black

    let preview = AVCaptureVideoPreviewLayer(session: session)
    preview.videoGravity = .resizeAspectFill
    preview.frame = view.bounds
    view.layer.addSublayer(preview)
    previewLayer = preview

    let cancelButton = UIButton(type: .system)
    cancelButton.translatesAutoresizingMaskIntoConstraints = false
    cancelButton.backgroundColor = UIColor.black.withAlphaComponent(0.65)
    cancelButton.tintColor = .white
    cancelButton.layer.cornerRadius = 22
    cancelButton.layer.borderWidth = 1
    cancelButton.layer.borderColor = UIColor.white.withAlphaComponent(0.24).cgColor
    cancelButton.accessibilityLabel = "Cancel"
    if #available(iOS 13.0, *) {
      let config = UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
      cancelButton.setImage(UIImage(systemName: "xmark", withConfiguration: config), for: .normal)
    } else {
      cancelButton.setTitle("Cancel", for: .normal)
      cancelButton.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
    }
    cancelButton.addTarget(self, action: #selector(handleCancelTap), for: .touchUpInside)

    view.addSubview(cancelButton)
    NSLayoutConstraint.activate([
      cancelButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
      cancelButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
      cancelButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
      cancelButton.heightAnchor.constraint(equalToConstant: 44),
    ])
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    previewLayer?.frame = view.bounds
  }

  @objc private func handleCancelTap() {
    onCancel()
  }
}

// MARK: - 6. Ads Handler

private final class AdsHandler {
  private let channel: FlutterMethodChannel

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.ledstudio.app/ads",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "initialize":
      // Safe no-op until GoogleMobileAds (GADMobileAds.sharedInstance().start) is linked.
      result(nil)

    case "preloadRewardedAd":
      // Drop-in point for GADRewardedAd.load(withAdUnitID:request:) once AdMob unit IDs are configured.
      result(false)

    case "showRewardedAd":
      // Returns "no_fill" cleanly until a loaded GADRewardedAd is presented and reports
      // "granted" (userDidEarnReward) or "dismissed" (adDidDismissFullScreenContent).
      result("no_fill")

    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

// MARK: - 7. Hardware Input Handler

private final class HardwareInputHandler: NSObject, FlutterStreamHandler {
  private let eventChannel: FlutterEventChannel
  private let motionManager = CMMotionManager()
  private let motionQueue: OperationQueue = {
    let queue = OperationQueue()
    queue.name = "com.ledstudio.app.hardware_input.motion"
    queue.maxConcurrentOperationCount = 1
    queue.qualityOfService = .utility
    return queue
  }()

  private var eventSink: FlutterEventSink?
  private var isListening = false
  private var isObservingVolume = false
  private var lastVolume: Float = 0.0
  private var lastShakeTimeMs: Int64 = 0
  private var gravityX: Double = 0.0
  private var gravityY: Double = 0.0
  private var gravityZ: Double = 0.0
  private var hasGravity = false

  init(messenger: FlutterBinaryMessenger) {
    eventChannel = FlutterEventChannel(
      name: "com.ledstudio.app/hardware_input_stream",
      binaryMessenger: messenger
    )
    super.init()
    eventChannel.setStreamHandler(self)
  }

  deinit {
    cleanup()
  }

  func cleanup() {
    isListening = false
    eventSink = nil
    motionManager.stopAccelerometerUpdates()
    motionQueue.cancelAllOperations()
    hasGravity = false
    gravityX = 0.0
    gravityY = 0.0
    gravityZ = 0.0
    if isObservingVolume {
      AVAudioSession.sharedInstance().removeObserver(self, forKeyPath: "outputVolume")
      isObservingVolume = false
    }
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    motionManager.stopAccelerometerUpdates()
    motionQueue.cancelAllOperations()
    eventSink = events
    isListening = true
    hasGravity = false
    gravityX = 0.0
    gravityY = 0.0
    gravityZ = 0.0
    lastShakeTimeMs = 0

    if motionManager.isAccelerometerAvailable {
      motionManager.accelerometerUpdateInterval = 1.0 / 25.0
      motionManager.startAccelerometerUpdates(to: motionQueue) { [weak self] data, _ in
        guard let self, self.isListening, let data else { return }
        let rawX = data.acceleration.x
        let rawY = data.acceleration.y
        let rawZ = data.acceleration.z
        if !self.hasGravity {
          self.gravityX = rawX
          self.gravityY = rawY
          self.gravityZ = rawZ
          self.hasGravity = true
          return
        }
        let alpha = 0.8
        self.gravityX = alpha * self.gravityX + (1.0 - alpha) * rawX
        self.gravityY = alpha * self.gravityY + (1.0 - alpha) * rawY
        self.gravityZ = alpha * self.gravityZ + (1.0 - alpha) * rawZ

        let ax = (rawX - self.gravityX) * 9.80665
        let ay = (rawY - self.gravityY) * 9.80665
        let az = (rawZ - self.gravityZ) * 9.80665
        let magnitude = sqrt(ax * ax + ay * ay + az * az)
        guard magnitude.isFinite, magnitude >= 14.0 else { return }

        let nowMs = Int64(ProcessInfo.processInfo.systemUptime * 1000.0)
        guard (nowMs - self.lastShakeTimeMs) >= 800 else { return }
        self.lastShakeTimeMs = nowMs

        DispatchQueue.main.async { [weak self] in
          guard let self, self.isListening else { return }
          self.eventSink?("wrist_shake")
        }
      }
    }

    let session = AVAudioSession.sharedInstance()
    if !isObservingVolume {
      if session.category != .playAndRecord && session.category != .record {
        try? session.setCategory(.ambient, options: [.mixWithOthers])
      }
      try? session.setActive(true)
      lastVolume = session.outputVolume
      session.addObserver(self, forKeyPath: "outputVolume", options: [.new], context: nil)
      isObservingVolume = true
    }

    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    cleanup()
    return nil
  }

  override func observeValue(
    forKeyPath keyPath: String?,
    of object: Any?,
    change: [NSKeyValueChangeKey: Any]?,
    context: UnsafeMutableRawPointer?
  ) {
    guard keyPath == "outputVolume" else {
      super.observeValue(forKeyPath: keyPath, of: object, change: change, context: context)
      return
    }

    let newVol = (change?[.newKey] as? NSNumber)?.floatValue
      ?? AVAudioSession.sharedInstance().outputVolume

    DispatchQueue.main.async { [weak self] in
      guard let self, self.isListening else { return }
      let delta = newVol - self.lastVolume
      if abs(delta) > 0.001 {
        if newVol < self.lastVolume {
          self.eventSink?("volume_down")
        } else if newVol > self.lastVolume {
          self.eventSink?("volume_up")
        }
        self.lastVolume = newVol
      }
    }
  }
}

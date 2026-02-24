import AVFoundation
import Flutter
import UIKit

public class SwiftSoundGeneratorPlugin: NSObject, FlutterPlugin {
  var onChangeIsPlaying: BetterEventChannel?
  var onOneCycleDataHandler: BetterEventChannel?
  var sampleRate: Double = 44100
  var isPlaying: Bool = false
  
  var targetCarrierFrequency: Double = 200.0
  var currentCarrierFrequency: Double = 200.0
  var targetBinauralFrequency: Double = 10.0
  var currentBinauralFrequency: Double = 10.0
  var targetVolume: Double = 0.5
  var currentVolume: Double = 0.0
  var smoothingFactor: Double = 0.005
  var isStopping: Bool = false
  var waveType: String = "SINE"
  
  var audioEngine: AVAudioEngine?
  var playerNode: AVAudioPlayerNode?
  var leftPhase: Double = 0
  var rightPhase: Double = 0

  public static func register(with registrar: FlutterPluginRegistrar) {
    _ = SwiftSoundGeneratorPlugin(registrar: registrar)
  }

  public init(registrar: FlutterPluginRegistrar) {
    super.init()
    
    let methodChannel = FlutterMethodChannel(
      name: "sound_generator", binaryMessenger: registrar.messenger())
    self.onChangeIsPlaying = BetterEventChannel(
      name: "io.github.mertguner.sound_generator/onChangeIsPlaying",
      messenger: registrar.messenger())
    self.onOneCycleDataHandler = BetterEventChannel(
      name: "io.github.mertguner.sound_generator/onOneCycleDataHandler",
      messenger: registrar.messenger())
    registrar.addMethodCallDelegate(self, channel: methodChannel)
  }
  
  func setupAudioEngine() {
    audioEngine = AVAudioEngine()
    playerNode = AVAudioPlayerNode()
    
    guard let engine = audioEngine, let player = playerNode else { return }
    
    engine.attach(player)
    
    let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
    engine.connect(player, to: engine.mainMixerNode, format: format)
    
    do {
      try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
      try AVAudioSession.sharedInstance().setActive(true)
      try engine.start()
    } catch {
      print("Audio engine error: \(error)")
    }
  }
  
  func generateSample(phase: Double, vol: Double) -> Float {
    var value: Double
    switch waveType {
    case "SQUAREWAVE":
      value = sin(phase) >= 0 ? 1.0 : -1.0
    case "TRIANGLE":
      value = 2.0 * abs(2.0 * (phase / (2 * .pi) - floor(phase / (2 * .pi) + 0.5))) - 1.0
    case "SAWTOOTH":
      value = 2.0 * (phase / (2 * .pi) - floor(phase / (2 * .pi) + 0.5))
    default:
      value = sin(phase)
    }
    return Float(value * vol)
  }
  
  func startBinauralPlayback() {
    guard let engine = audioEngine, let player = playerNode else {
      setupAudioEngine()
      startBinauralPlayback()
      return
    }
    
    isPlaying = true
    isStopping = false
    currentVolume = 0.0
    onChangeIsPlaying?.sendEvent(event: true)
    
    let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
    let bufferSize: AVAudioFrameCount = 4096
    
    leftPhase = 0
    rightPhase = 0
    currentCarrierFrequency = targetCarrierFrequency
    currentBinauralFrequency = targetBinauralFrequency
    
    func scheduleBuffer() {
      guard self.isPlaying else { return }
      
      guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: bufferSize) else { return }
      buffer.frameLength = bufferSize
      
      let leftChannel = buffer.floatChannelData?[0]
      let rightChannel = buffer.floatChannelData?[1]
      
      for i in 0..<Int(bufferSize) {
        if self.isStopping {
            self.currentVolume += (0.0 - self.currentVolume) * (self.smoothingFactor * 2.0)
            if self.currentVolume < 0.001 {
                self.isPlaying = false
                self.isStopping = false
                self.playerNode?.stop()
                self.onChangeIsPlaying?.sendEvent(event: false)
                return
            }
        } else {
            self.currentVolume += (self.targetVolume - self.currentVolume) * self.smoothingFactor
        }
        
        self.currentCarrierFrequency += (self.targetCarrierFrequency - self.currentCarrierFrequency) * self.smoothingFactor
        self.currentBinauralFrequency += (self.targetBinauralFrequency - self.currentBinauralFrequency) * self.smoothingFactor
        
        let leftFreq = self.currentCarrierFrequency
        let rightFreq = self.currentCarrierFrequency + self.currentBinauralFrequency
        
        let leftPhaseIncrement = 2.0 * .pi * leftFreq / self.sampleRate
        let rightPhaseIncrement = 2.0 * .pi * rightFreq / self.sampleRate
        
        leftChannel?[i] = self.generateSample(phase: self.leftPhase, vol: self.currentVolume)
        rightChannel?[i] = self.generateSample(phase: self.rightPhase, vol: self.currentVolume)
        
        self.leftPhase += leftPhaseIncrement
        self.rightPhase += rightPhaseIncrement
        
        if self.leftPhase > 2 * .pi { self.leftPhase -= 2 * .pi }
        if self.rightPhase > 2 * .pi { self.rightPhase -= 2 * .pi }
      }
      
      player.scheduleBuffer(buffer) {
        DispatchQueue.main.async {
          scheduleBuffer()
        }
      }
    }
    
    player.play()
    scheduleBuffer()
  }
  
  func stopPlayback() {
    isStopping = true
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getPlatformVersion":
      result("iOS " + UIDevice.current.systemVersion)
    case "init":
      setupAudioEngine()
      result(true)
    case "release":
      isPlaying = false
      playerNode?.stop()
      audioEngine?.stop()
      result(nil)
    case "play":
      startBinauralPlayback()
      result(nil)
    case "stop":
      stopPlayback()
      result(nil)
    case "dB":
      if targetVolume >= 0.000001 {
        result(20.0 * log10(targetVolume))
      } else {
        result(-120.0)
      }
    case "volume":
      result(targetVolume)
    case "isPlaying":
      result(isPlaying)
    case "setAutoUpdateOneCycleSample":
      result(nil)
    case "setFrequency":
      let args = call.arguments as! [String: Any]
      targetCarrierFrequency = args["frequency"] as! Double
      result(nil)
    case "setBinauralFrequency":
      let args = call.arguments as! [String: Any]
      targetBinauralFrequency = args["binauralFrequency"] as! Double
      result(nil)
    case "setWaveform":
      let args = call.arguments as! [String: Any]
      waveType = args["waveType"] as! String
      result(nil)
    case "setBalance":
      result(nil)
    case "setVolume":
      let args = call.arguments as! [String: Any]
      targetVolume = max(0, min(1, args["volume"] as! Double))
      result(nil)
    case "setDecibel":
      let args = call.arguments as! [String: Any]
      let dB = max(-120, min(0, args["dB"] as! Double))
      targetVolume = pow(10.0, dB / 20.0)
      result(nil)
    case "getSampleRate":
      result(Int(sampleRate))
    case "refreshOneCycleData":
      result(nil)
    case "setCleanStart":
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

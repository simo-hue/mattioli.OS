import Flutter
import WatchConnectivity

/// Each side sends complete, replaceable application contexts. While the
/// Watch is active it can also wake iOS and request a direct, fresh reply.
final class WatchBridge: NSObject, WCSessionDelegate {
  private static let shared = WatchBridge()
  private var channel: FlutterMethodChannel?
  private var outgoing: [String: Any]?
  private var latestBatch: String?
  private var replies = [UUID: ([String: Any]) -> Void]()

  static func register(_ messenger: FlutterBinaryMessenger) {
    guard WCSession.isSupported() else { return }
    let bridge = shared
    let channel = FlutterMethodChannel(name: "evolve/watch", binaryMessenger: messenger)
    bridge.channel = channel
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "read":
        let value = bridge.latestBatch ?? bridge.receivedBatch
        bridge.latestBatch = nil
        result(value)
      case "publish":
        guard let json = call.arguments as? String,
              let data = try? (Data(json.utf8) as NSData).compressed(using: .zlib) else {
          result(FlutterError(code: "encoding", message: nil, details: nil))
          return
        }
        bridge.publish(data as Data)
        result(nil)
      default: result(FlutterMethodNotImplemented)
      }
    }
    let session = WCSession.default
    session.delegate = bridge
    if session.activationState == .notActivated { session.activate() }
  }

  private var receivedBatch: String? {
    guard WCSession.default.activationState == .activated else { return nil }
    return WCSession.default.receivedApplicationContext["outbox"] as? String
  }

  private func publish(_ data: Data) {
    let session = WCSession.default
    let previous = outgoing ?? (session.activationState == .activated ? session.applicationContext : [:])
    let packet: [String: Any] = previous["snapshot"] as? Data == data ? previous :
      ["snapshot": data, "revision": Date().timeIntervalSince1970]
    outgoing = packet
    let waiting = replies.values
    replies.removeAll()
    for reply in waiting { reply(packet) }
    guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled,
          !NSDictionary(dictionary: packet).isEqual(to: session.applicationContext) else { return }
    do { try session.updateApplicationContext(packet) }
    catch { NSLog("Evolve Watch transfer deferred (%ld)", (error as NSError).code) }
  }

  private func refresh() {
    DispatchQueue.main.async { self.channel?.invokeMethod("refresh", arguments: nil) }
  }

  func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
    if state == .activated { refresh() }
  }

  func session(_ session: WCSession, didReceiveMessage message: [String: Any],
               replyHandler: @escaping ([String: Any]) -> Void) {
    DispatchQueue.main.async {
      let id = UUID()
      self.replies[id] = replyHandler
      self.latestBatch = message["outbox"] as? String
      self.channel?.invokeMethod("refresh", arguments: nil)
      // A slow network mustn't strand a Watch request. Its journal retries.
      DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
        self.replies.removeValue(forKey: id)?([:])
      }
    }
  }

  func sessionWatchStateDidChange(_ session: WCSession) { refresh() }
  func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) { refresh() }
  func sessionDidBecomeInactive(_ session: WCSession) {}
  func sessionDidDeactivate(_ session: WCSession) {
    DispatchQueue.main.async {
      self.outgoing = nil
      self.latestBatch = nil
      for reply in self.replies.values { reply([:]) }
      self.replies.removeAll()
      session.activate()
    }
  }
}

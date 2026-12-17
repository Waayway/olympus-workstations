// Relaunches Discord when macOS has lost track of its process.
//
// /Applications/Discord.app is a small launcher that exec()s the real app
// (~/Library/Application Support/discord/{app,phoenix}-*/Discord.app) in place.
// LaunchServices launched the launcher under that pid, the real app then checks
// in from another bundle, and LaunchServices drops the pid: the app is listed in
// NSWorkspace with processIdentifier -1. Tools that find apps by pid (AeroSpace)
// never see its windows. Opening the real bundle through LaunchServices
// registers it properly, so that is what this does, once, right after a launch.
import AppKit
import Darwin

let bundleID = "com.hnc.Discord"
var lastRelaunch = Date.distantPast
var busy = false

func pids(under bundle: URL) -> [pid_t] {
  let prefix = bundle.path + "/Contents/MacOS/"
  var all = [pid_t](repeating: 0, count: 8192)
  let bytes = proc_listallpids(&all, Int32(MemoryLayout<pid_t>.size * all.count))
  guard bytes > 0 else { return [] }
  var found: [pid_t] = []
  var buf = [CChar](repeating: 0, count: 4096)
  for pid in all.prefix(Int(bytes)) where pid > 0 {
    if proc_pidpath(pid, &buf, UInt32(buf.count)) > 0, String(cString: buf).hasPrefix(prefix) {
      found.append(pid)
    }
  }
  return found
}

func unregistered() -> URL? {
  for app in NSWorkspace.shared.runningApplications
  where app.bundleIdentifier == bundleID && app.processIdentifier == -1 {
    if let url = app.bundleURL, !url.path.hasPrefix("/Applications/") { return url }
  }
  return nil
}

func check() {
  guard !busy, Date().timeIntervalSince(lastRelaunch) > 30, let bundle = unregistered() else { return }
  busy = true
  // Still unregistered a few seconds later: not a launch in progress.
  DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
    defer { busy = false }
    guard let again = unregistered(), again == bundle else { return }
    let running = pids(under: bundle)
    guard !running.isEmpty else { return }
    lastRelaunch = Date()
    NSLog("discord-register: relaunching %@ through LaunchServices", bundle.path)
    running.forEach { kill($0, SIGTERM) }
    for _ in 0..<50 where !pids(under: bundle).isEmpty { usleep(100_000) }
    pids(under: bundle).forEach { kill($0, SIGKILL) }
    usleep(300_000)
    NSWorkspace.shared.openApplication(at: bundle, configuration: NSWorkspace.OpenConfiguration())
  }
}

func scheduleChecks() {
  for delay in [2.0, 6.0, 12.0, 25.0, 45.0] {
    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { check() }
  }
}

let center = NSWorkspace.shared.notificationCenter
for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didActivateApplicationNotification] {
  center.addObserver(forName: name, object: nil, queue: .main) { note in
    let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
    if app?.bundleIdentifier == bundleID { scheduleChecks() }
  }
}
scheduleChecks()
RunLoop.main.run()

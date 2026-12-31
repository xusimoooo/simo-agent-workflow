import AppKit
import ApplicationServices

struct Job: Decodable {
  let account: String
  let profile: String
  let project: String?
  let aspectRatio, resolution, prompt, mode: String
  let images: [String]
}

struct Stop: Error, CustomStringConvertible {
  let description: String
  init(_ message: String) { description = message }
}

let chromeID = "com.google.Chrome"
let projectName = "2api · Google Flow"
let rootURL = "https://flow.google.com"
let fm = FileManager.default
func progress(_ msg: String) {
  FileHandle.standardError.write(Data((msg + "\n").utf8))
}
func send(_ obj: [String: String]) {
  let data = try! JSONSerialization.data(withJSONObject: obj)
  FileHandle.standardOutput.write(data + Data([10]))
}
func settleUI(_ s: Double = 0.22) { RunLoop.current.run(until: Date(timeIntervalSinceNow: s)) }
func waitFor<T>(_ label: String, seconds: Double = 10, _ check: () throws -> T?) throws -> T {
  let end = ProcessInfo.processInfo.systemUptime + seconds
  repeat {
    if let value = try check() { return value }
    settleUI()
  } while ProcessInfo.processInfo.systemUptime < end
  throw Stop("Flow 等待超时：" + label)
}

typealias AX = AXUIElement
extension AXUIElement {
  func get(_ key: String) -> AnyObject? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(self, key as CFString, &value) == .success else {
      return nil
    }
    return value
  }
  func str(_ key: String) -> String { get(key) as? String ?? "" }
  var label: String {
    for k in ["AXTitle", "AXDescription", "AXPlaceholderValue"] {
      let v = str(k)
      if !v.isEmpty { return v }
    }
    return str("AXRole") == "AXStaticText" ? str("AXValue") : ""
  }
  var role: String { str("AXRole") }
  var checked: Bool { (get("AXValue") as? NSNumber)?.boolValue == true || str("AXValue") == "1" }
  var children: [AX] { self.get("AXChildren") as? [AX] ?? [] }
  var url: URL? { self.get("AXURL") as? URL }
  var enabled: Bool { (get("AXEnabled") as? NSNumber)?.boolValue != false }
  func nodes(limit: Int = 900) -> [AX] {
    var stack = [self]
    var result = [AX]()
    while let n = stack.popLast(), result.count < limit {
      result.append(n)
      if n !== self && n.role == "AXWebArea" { continue }
      stack.append(contentsOf: n.children.reversed())
    }
    return result
  }
  func press() throws {
    guard enabled, AXUIElementPerformAction(self, "AXPress" as CFString) == .success else {
      throw Stop("Flow 控件不可操作（\(role)）")
    }
    settleUI()
  }
  func set(_ key: String, _ v: AnyObject) -> Bool {
    AXUIElementSetAttributeValue(self, key as CFString, v) == .success
  }
  func first(_ labels: [String], role: String? = nil) -> AX? {
    nodes().first { (role == nil || $0.role == role) && labels.contains($0.label) }
  }
}

final class Flow {
  let job: Job
  var app: NSRunningApplication!
  var chrome: AX!
  var projectID = ""
  var userPrefix = ""
  var committed = false
  var lastStage = "启动"
  var editorURL: String?
  var pageURL: String { rootURL + userPrefix + "project/" + projectID }
  init(_ job: Job) { self.job = job }
  func stage(_ label: String) {
    lastStage = label
    progress(label)
  }
  var frontWindow: AX? {
    guard let win = chrome?.get("AXFocusedWindow"), CFGetTypeID(win) == AXUIElementGetTypeID()
    else { return nil }
    return (win as! AX)
  }
  var web: AX? {
    frontWindow?.nodes(limit: 320).first(where: { $0.role == "AXWebArea" && $0.url != nil })
  }
  func activate(_ proc: NSRunningApplication) {
    app = proc
    chrome = AXUIElementCreateApplication(proc.processIdentifier)
    AXUIElementSetMessagingTimeout(chrome, 3)
    _ = chrome.set("AXEnhancedUserInterface", kCFBooleanTrue)
    _ = chrome.set("AXManualAccessibility", kCFBooleanTrue)
  }
  func checkedPage(_ allowEditor: Bool = false) throws -> AX {
    guard let w = web, let url = w.url, url.scheme == "https", url.host == "flow.google.com",
      url.port == nil, !projectID.isEmpty,
      url.path == userPrefix + "project/" + projectID
        || (allowEditor && url.path.hasPrefix(userPrefix + "project/" + projectID + "/edit/"))
    else { throw Stop("当前 Chrome 标签页已切换或项目不匹配，操作已停止") }
    return w
  }
  func open(_ url: URL) throws {
    let conf = NSWorkspace.OpenConfiguration()
    conf.activates = true
    let applicationURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: chromeID)
    guard let applicationURL else { throw Stop("缺少 Chrome") }
    var done = false
    NSWorkspace.shared.open([url], withApplicationAt: applicationURL, configuration: conf) {
      proc, _ in
      if let proc { self.activate(proc) }
      done = true
    }
    _ = try waitFor("打开 Chrome", seconds: 15) { done ? true : nil }
    guard app != nil else { throw Stop("无法打开 Chrome") }
  }
  func login() throws -> AX {
    guard AXIsProcessTrusted() else { throw Stop("本机启动端缺少辅助功能授权，无法通过 Chrome 使用 Flow") }
    stage("检查 Flow 登录账号")
    var loc = URLComponents(string: rootURL + "/")!
    loc.queryItems = [URLQueryItem(name: "authuser", value: job.account)]
    try open(loc.url!)
    var picked = false
    return try waitFor("请在个人 Chrome 中登录目标 Google Flow 账号", seconds: 28) {
      guard let area = self.web, let url = area.url else { return nil }
      if url.scheme == "chrome", url.host == "profile-picker", !picked,
        let b = area.first([
          "Open \(job.profile) profile", "打开\(job.profile)个人资料", "打开 \(job.profile) 个人资料",
        ])
      {
        picked = true
        try b.press()
        return nil
      }
      if url.host == "accounts.google.com" { throw Stop("需要在个人 Chrome 里登录目标 Flow 账号") }
      guard url.scheme == "https", url.host == "flow.google.com", url.port == nil,
        url.path.range(of: "^/(u/[0-9]+/?)?$", options: .regularExpression) != nil
      else { return nil }
      let entries = area.nodes(limit: 180)
      let account = entries.first { item in
        guard item.role == "AXButton" else { return false }
        let label = item.label
        return ["Google 账号", "Google 帐号", "Google Account"].contains(where: label.hasPrefix)
          && label.contains("@")
      }
      guard let account else { return nil }
      guard account.label.lowercased().contains("(" + job.account.lowercased() + ")") else {
        throw Stop("Chrome 当前 Google 账号不符，未上传或生成图片")
      }
      self.userPrefix = url.path.hasSuffix("/") ? url.path : url.path + "/"
      return area
    }
  }
  func run() throws {
    let home = try login()
    if job.mode == "check" {
      send(["status": "account-ok"])
      return
    }
    try runProject(home)
  }
}

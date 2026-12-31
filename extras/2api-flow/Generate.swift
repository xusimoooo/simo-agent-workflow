import AppKit

extension Flow {
  func control(_ labels: [String], role: String? = nil, editor: Bool = false, seconds: Double = 6)
    throws -> AX
  {
    try waitFor(labels[0], seconds: seconds) {
      try self.checkedPage(editor).first(labels, role: role)
    }
  }
  func key(_ code: CGKeyCode, command: Bool = false) throws {
    _ = try checkedPage(true)
    guard app.isActive else { throw Stop("Chrome 已失去焦点，未发送按键") }
    for state in [true, false] {
      guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: state) else {
        throw Stop("无法发送按键")
      }
      event.flags = command ? .maskCommand : []
      event.postToPid(app.processIdentifier)
    }
    settleUI()
  }
  func navigateFromHome(_ home: AX) throws {
    guard let cur = web, cur.url == home.url, app.isActive,
      cur.nodes(limit: 220).contains(where: {
        $0.role == "AXButton" && $0.label.contains("(" + job.account + ")")
      })
    else { throw Stop("访问项目前登录状态已变化") }
    let tabs = cur.first(["项目", "Projects"])
    if let tabs, !tabs.checked { try tabs.press() }
    let card: AX = try waitFor("已绑定项目不可见，请检查账号或项目标题") {
      guard let area = self.web, area.url == home.url else { throw Stop("Flow 页面已切换") }
      return area.nodes().first { item in
        item.url?.path == self.userPrefix + "project/" + self.projectID || item.label == projectName
      }
    }
    try card.press()
  }
  func openProject(_ home: AX) throws {
    stage("核对 Flow 项目")
    guard home.url == web?.url else { throw Stop("开始前页面已切换") }
    if let id = job.project {
      projectID = id
      try navigateFromHome(home)
    } else {
      let tab: AX = try waitFor("项目标签") { self.web?.first(["项目", "Projects"]) }
      if !tab.checked { try tab.press() }
      let create: AX = try waitFor("新建项目") {
        self.web?.first(["新建项目", "New project", "New Project"])
      }
      guard let cur = web, cur.url == home.url,
        cur.nodes(limit: 220).contains(where: {
          $0.role == "AXButton" && $0.label.contains("(" + job.account + ")")
        })
      else { throw Stop("创建前登录状态已变化") }
      try create.press()
      let id: String = try waitFor("创建独立项目", seconds: 24) {
        guard let url = self.web?.url, url.host == "flow.google.com",
          url.path.hasPrefix(self.userPrefix + "project/"),
          UUID(uuidString: url.lastPathComponent) != nil
        else { return nil }
        return url.lastPathComponent
      }
      projectID = id
      send(["created": id])
    }
    let field: AX = try waitFor("打开项目", seconds: 25) {
      guard let w = try? self.checkedPage() else { return nil }
      return w.nodes(limit: 95).first {
        $0.role == "AXTextField" && ["可编辑文本", "Editable text"].contains($0.label)
      }
    }
    if job.project == nil {
      guard field.set("AXFocused", kCFBooleanTrue), field.set("AXValue", projectName as CFString)
      else { throw Stop("无法写入测试项目名") }
      try key(36)
    }
    _ = try waitFor("专用项目名称与配置不符", seconds: 5) {
      try self.checkedPage().nodes(limit: 75).first {
        $0.role == "AXHeading" && $0.label == projectName
      }
    }
    stage("已核对个人 Flow 项目")
  }
  func options() throws {
    let page = try checkedPage()
    if page.first(["智能体设置", "Agent settings"]) != nil
      && page.first(["Flow 智能体", "Flow Agent"]) == nil
    {
      try page.first(["关闭", "Close"], role: "AXButton")?.press()
      settleUI(0.45)
    }
    let agent = try control(["Flow 智能体", "Flow Agent", "Flow agent"])
    if agent.checked { try agent.press() }
    try control(["设置触发器", "Settings trigger", "Settings Trigger"]).press()
    let img = try control(["图片", "Image"], role: "AXRadioButton")
    if !img.checked { try img.press() }
    try control(["选择模型系列", "Select model family"]).press()
    try control(["🍌 Nano Banana 3", "Nano Banana 3"]).press()
    let ratio: AX = try waitFor("宽高比") {
      try self.checkedPage().nodes().first {
        $0.role == "AXPopUpButton"
          && ($0.label.hasPrefix("宽高比") || $0.label.hasPrefix("Aspect ratio"))
      }
    }
    if !ratio.label.hasSuffix(job.aspectRatio) {
      try ratio.press()
      let entry: AX = try waitFor("选择 " + job.aspectRatio) {
        try self.checkedPage().nodes().first { $0.label.hasPrefix(self.job.aspectRatio + " ") }
      }
      try entry.press()
    }
    for option in [job.resolution, "x1"] {
      let radio = try control([option], role: "AXRadioButton")
      if !radio.checked { try radio.press() }
    }
    let controls = try checkedPage().nodes()
    guard
      [job.resolution, "x1"].allSatisfy({ val in
        controls.contains { $0.role == "AXRadioButton" && $0.label == val && $0.checked }
      }),
      controls.contains(where: { $0.role == "AXPopUpButton" && $0.label.hasSuffix(job.aspectRatio) }
      ),
      controls.contains(where: {
        ["0 个点数", "0 credits", "0 Credits", "0 AI credits"].contains($0.label)
      })
    else { throw Stop("未能确认分辨率、单张、比例和 0 点数") }
    try key(53)
    stage("已选择 Nano Banana 3 " + job.aspectRatio + " " + job.resolution + " ×1，0 点数")
  }
  func runProject(_ home: AX) throws {
    if job.mode.hasPrefix("recover:") {
      guard let id = job.project, let imageID = UUID(uuidString: String(job.mode.dropFirst(8)))
      else { throw Stop("请指定原项目的素材 ID") }
      projectID = id
      committed = true
      send(["committed": "yes"])
      stage("只下载已生成的图片，不提交新请求")
      try navigateFromHome(home)
      let tile: AX = try waitFor("打开历史结果", seconds: 24) { try? self.tiles().first }
      try tile.press()
      _ = try waitFor("确认结果 ID", seconds: 10) {
        try self.checkedPage(true).url?.lastPathComponent == imageID.uuidString.lowercased()
          ? true : nil
      }
      try collect()
      return
    }
    guard job.mode == "prepare" || (job.mode == "generate" && job.project != nil) else { throw Stop("生成前请绑定项目") }
    try openProject(home)
    try options()
    if job.mode == "prepare" {
      send(["status": "ready", "project": pageURL])
      return
    }
    try generate()
  }
}

extension Flow {
  func promptField() throws -> AX {
    try control(
      ["您希望创作什么？", "What do you want to create?", "What would you like to create?"],
      role: "AXTextArea")
  }
  private func sameText(_ a: String, _ b: String) -> Bool {
    a.split(whereSeparator: { $0.isWhitespace }) == b.split(whereSeparator: { $0.isWhitespace })
  }
  private func clean(_ text: String) -> String {
    text.lowercased().filter { $0.isLetter || $0.isNumber }
  }
  func generate() throws {
    stage("核对素材与提示词")
    if !job.images.isEmpty { throw Stop("Flow 参考图确认尚未完成，请明确使用原 Gemini App 通道") }
    let area = try promptField()
    guard
      area.str("AXValue").trimmingCharacters(
        in: CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
      ).isEmpty
    else { throw Stop("输入框已有内容，未覆盖") }
    guard area.set("AXFocused", kCFBooleanTrue), area.set("AXValue", job.prompt as CFString)
    else { throw Stop("无法输入提示词") }
    settleUI(0.55)
    let field = try promptField()
    guard sameText(field.str("AXValue"), job.prompt) else { throw Stop("输入框与原提示词不符") }
    let button = try control(["开始生成", "Generate", "Create"], role: "AXButton")
    guard button.enabled else { throw Stop("提示词未被 Flow 接收") }
    let before = try tiles()
    guard !busy(try checkedPage()) else { throw Stop("项目中已有生成任务，请稍后再试") }
    guard app.isActive,
      try checkedPage().first(["Flow 智能体", "Flow Agent", "Flow agent"])?.checked == false
    else { throw Stop("Chrome 状态已变化，未生成") }
    committed = true
    send(["committed": "yes"])
    stage("提交单张任务")
    try button.press()
    let selected: AX = try waitFor("等待本次图片", seconds: 112) {
      let w = try self.checkedPage()
      let parts = w.nodes()
      if parts.contains(where: {
        ["重试", "Retry", "生成失败", "出了点问题", "Something went wrong"].contains($0.label)
      }) {
        throw Stop("Flow 报告生成失败，请在项目中核对")
      }
      let current = self.tiles(in: parts)
      guard let tile = current.first, !self.busy(w),
        current.count > before.count || (before.first != nil && !CFEqual(tile, before[0]))
      else { return nil }
      return tile
    }
    stage("核对本次图片详情")
    try selected.press()
    try collect()
  }
  private func tiles(in list: [AX]) -> [AX] {
    list.filter {
      $0.role == "AXImage"
        && ["显示用户图片的图块", "Tile showing user's image", "Tile showing user image"].contains($0.label)
    }
  }
  private func tiles() throws -> [AX] { tiles(in: try checkedPage().nodes()) }
  private func busy(_ w: AX) -> Bool {
    w.nodes(limit: 130).contains { item in
      guard item.role == "AXStaticText" else { return false }
      return ["已加入队列", "Queued", "In queue", "正在生成…"].contains(item.label)
        || item.label.range(of: "^[0-9]{1,3}%$", options: .regularExpression) != nil
    }
  }
  func collect() throws {
    let info = try control(
      ["显示资源信息", "Show asset info", "Show asset information"], editor: true, seconds: 14)
    let view = try checkedPage(true)
    guard let url = view.url, url.path.hasPrefix(userPrefix + "project/" + projectID + "/edit/"),
      UUID(uuidString: url.lastPathComponent) != nil
    else { throw Stop("无法核对图片链接") }
    editorURL = url.absoluteString
    send(["committed": "yes", "editor": url.absoluteString])
    try info.press()
    let panel = try control(["素材资源信息", "Asset information", "Asset info"], editor: true)
    settleUI(0.7)
    let labels = panel.nodes().map { $0.label }
    guard labels.contains(where: { sameText($0, job.prompt) }) else {
      throw Stop("素材记录与请求不匹配，未取用旧图")
    }
    guard labels.contains(where: { ["🍌 Nano Banana 3", "Nano Banana 3"].contains($0) }),
      labels.contains(job.aspectRatio),
      labels.contains(where: {
        ["分辨率：" + job.resolution, "Resolution: " + job.resolution].contains($0)
      })
    else {
      throw Stop("Flow 资源记录未确认目标模型、比例和分辨率")
    }
    let name = panel.nodes().first { $0.role == "AXHeading" }?.label ?? ""
    guard !name.isEmpty else { throw Stop("无法确认图片名称") }
    stage("已核对提示、模型、画幅与分辨率")
    try key(53)
    try control(["下载媒体内容", "Download media", "Download"], editor: true).press()
    let original: AX = try waitFor("原始大小") {
      try self.checkedPage(true).nodes().first { n in
        let t = n.label.lowercased()
        return t.contains(self.job.resolution.lowercased())
          && (t.contains("原始大小") || t.contains("original"))
      }
    }
    let downloads = fm.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
    let prior = Set(try fm.contentsOfDirectory(atPath: downloads.path))
    guard try checkedPage(true).url == url else { throw Stop("图片已切换") }
    try original.press()
    stage("等待原始大小下载")
    let path: String = try waitFor("下载到 ~/Downloads（请检查 Chrome 下载设置）", seconds: 28) {
      let files = try fm.contentsOfDirectory(atPath: downloads.path).filter { file in
        let ext = (file as NSString).pathExtension.lowercased()
        guard !prior.contains(file), ["jpg", "jpeg", "png", "webp"].contains(ext) else {
          return false
        }
        let slug = self.clean(file)
        let title = self.clean(name)
        return !title.isEmpty && slug.hasPrefix(String(title.prefix(26)))
          && file.range(of: "_[a-f0-9]{8}( \\([0-9]+\\))?[.]", options: .regularExpression) != nil
      }
      if files.count > 1 { throw Stop("发现多个相同标题的下载结果，停止取图") }
      return files.first
    }
    if app.isActive, let w = try? checkedPage(true), w.url == url,
      w.first(["下载媒体内容", "Download media", "Download"]) != nil
    {
      try? key(13, command: true)
    }
    send([
      "status": "downloaded", "editor": url.absoluteString, "file": path, "project": pageURL,
      "committed": "yes",
    ])
  }
}

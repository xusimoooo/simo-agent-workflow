import Foundation

var driver: Flow?
do {
  let job = try JSONDecoder().decode(Job.self, from: FileHandle.standardInput.readDataToEndOfFile())
  let state = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
    ".local/state/2api-flow")
  let lock = open(
    state.appendingPathComponent("chrome.lock").path, O_CREAT | O_RDWR | O_NOFOLLOW, 0o600)
  guard lock >= 0, flock(lock, LOCK_EX | LOCK_NB) == 0 else {
    throw Stop("已有 Flow 任务在使用 Chrome，请等待该任务结束")
  }
  defer { close(lock) }
  let flow = Flow(job)
  driver = flow
  try flow.run()
} catch {
  let flow = driver
  send([
    "error": String(describing: error), "stage": flow?.lastStage ?? "启动",
    "committed": flow?.committed == true ? "yes" : "no", "project": flow?.projectID ?? "",
    "editor": flow?.editorURL ?? "",
  ])
  exit(1)
}

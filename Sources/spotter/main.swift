import Foundation
import SpotterCore

let usage = """
Spotter, from the command line.

  spotter run [--name NAME] [--url URL] -- COMMAND [ARGS...]
      Start COMMAND in the background, so it outlives this shell, and show it in Spotter.
      Its output goes to ~/.config/spotter/jobs/<id>.log. Prints the job's id.
      Output that shows progress ([12/500], 12/500 or 45%) shows how far along it is, and the time left.
  spotter jobs [--json]
      List jobs: running, done, failed, stopped or lost.
  spotter stop ID
      Stop a job and everything it started.
  spotter hook AGENT [EVENT]
      For an agent's hook config: reads one hook event on stdin and keeps the session in
      ~/.config/spotter/agents. AGENT: \(Agents.table.keys.sorted().joined(separator: ", ")).
      EVENT only for agents whose payload doesn't name it (copilot-cli).
  spotter task NAME [--of TOTAL]
      Start reporting long work; prints the task's id. Shows in the Tasks spotter.
  spotter task ID STEPS|done|failed [NOTE]
      Move it on (how many steps are done), or end it. NOTE says what is happening.
  spotter guide [--skill]
      How to write a spotter file, for a coding agent: every field, block type, alert and icon, with
      recipes. Agents without the Claude Code plugin can read it here. --skill prints it as a SKILL.md.
  spotter check FILE
      Check a spotter file before saving it: prints "ok", or what is wrong (and exits 1).
  spotter setup AGENT [remove]
      Add `spotter hook AGENT` to that agent's hook config (or take it out). Shows what it will change
      and asks first; the old file is kept as <file>.before-spotter. AGENT: \(Setup.configs.keys.sorted().joined(separator: ", ")).
  spotter mcp
      A read-only MCP server on stdin and stdout: list, get and check spotter files, and
      see what the menu bar shows (statuses only). Add it with: claude mcp add spotter -- spotter mcp
  spotter version

"""

/// How this command was started, as a full path: what a hook config should call (a link such as ~/.local/bin/spotter
/// stays valid when the app is rebuilt or upgraded).
func selfPath() -> String {
    let a = CommandLine.arguments[0]
    if a.hasPrefix("/") { return a }
    if a.contains("/") { return FileManager.default.currentDirectoryPath + "/" + a }
    let dirs = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":")
    return dirs.map { "\($0)/\(a)" }.first { FileManager.default.isExecutableFile(atPath: $0) } ?? a
}

func fail(_ m: String) -> Never {
    FileHandle.standardError.write(Data("spotter: \(m)\n".utf8))
    exit(1)
}

var args = Array(CommandLine.arguments.dropFirst())
switch args.first {
case "run":
    args.removeFirst()
    var name: String?, url: String?
    while let a = args.first, a != "--" {
        guard ["--name", "--url"].contains(a), args.count > 1 else { fail("unknown option \(a)\n\n\(usage)") }
        if a == "--name" { name = args[1] } else { url = args[1] }
        args.removeFirst(2)
    }
    guard args.first == "--", args.count > 1 else { fail("say what to run after --, like: spotter run -- npm run dev") }
    do {
        let id = try Jobs.start(Array(args.dropFirst()), name: name, url: url, supervisor: Bundle.main.executablePath ?? CommandLine.arguments[0])
        print(id)
        FileHandle.standardError.write(Data("Started \(id). Log: \(Jobs.log(id).path). Stop it with: spotter stop \(id)\n".utf8))
    } catch { fail("\(error)") }
case "jobs":
    let jobs = Jobs.list()
    if args.dropFirst().first == "--json" {
        print(JSON.array(jobs.map { id, j in .object([("_id", .string(id))] + (j.object ?? [])) }).pretty(), terminator: "")
    } else if jobs.isEmpty {
        print("No jobs. Start one with: spotter run -- COMMAND")
    } else {
        for (id, j) in jobs {
            let extra = [j["exit"].map { "exit \(Value.text($0))" }, j["url"]?.string].compactMap { $0 }.joined(separator: " · ")
            print([id, j["status"]?.string ?? "?", j["name"]?.string ?? "", extra].filter { !$0.isEmpty }.joined(separator: "  "))
        }
    }
case "stop":
    guard args.count == 2 else { fail("say which job: spotter stop ID") }
    do { try Jobs.stop(args[1]); print("Stopped \(args[1])") } catch { fail("\(error)") }
case "task":
    args.removeFirst()
    guard let first = args.first, !first.isEmpty else { fail("say what: spotter task NAME [--of TOTAL], or spotter task ID STEPS|done|failed [NOTE]") }
    if args.count >= 2, args[1] != "--of", Tasks.exists(first) {
        do { try Tasks.update(first, args[1], note: args.count > 2 ? args.dropFirst(2).joined(separator: " ") : nil) } catch { fail("\(error)") }
    } else {
        var total: Double?
        if let i = args.firstIndex(of: "--of") {
            guard i + 1 < args.count, let t = Double(args[i + 1]), t > 0 else { fail("--of takes the number of steps, like --of 120") }
            total = t
            args.removeSubrange(i...(i + 1))
        }
        guard args.count == 1 else { fail("no task \"\(first)\"; to start one: spotter task \"NAME\" [--of TOTAL]") }
        do { print(try Tasks.start(first, of: total)) } catch { fail("\(error)") }
    }
case "guide":
    print(args.contains("--skill") ? Guide.skill : Guide.text, terminator: "")
case "check":
    guard args.count == 2 else { fail("say which file: spotter check FILE") }
    guard let d = FileManager.default.contents(atPath: args[1]) else { fail("can't read \(args[1])") }
    let problem: String?
    do { problem = Spotter.check(try JSON.parse(d)) } catch { problem = "not JSON: \(error.message)" }
    let name = URL(fileURLWithPath: args[1]).deletingPathExtension().lastPathComponent
    if let problem { print(problem); exit(1) }
    print(SpotterStore.isID(name) ? "ok" : "ok, but name the file like \"my-spotter.json\" (lowercase letters, digits, - and _), or Spotter skips it")
case "setup":
    guard args.count >= 2, let cfg = Setup.configs[args[1]] else { fail("say which agent: spotter setup AGENT [remove]\nAGENT: \(Setup.configs.keys.sorted().joined(separator: ", "))") }
    let agent = args[1], remove = args.contains("remove"), yes = args.contains("--yes")
    let url = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory()).appending(path: cfg.file)
    var old: JSON?
    if let d = FileManager.default.contents(atPath: url.path), !d.isEmpty {
        // a file Spotter can't read exactly (comments, say) is never rewritten
        guard let j = try? JSON.parse(d) else { fail("\(url.path) isn't plain JSON, so it was left alone. The hooks to add by hand: https://spotter.sammatrix.in/install#h-agents") }
        old = j
    }
    let new = Setup.apply(old, agent: agent, spotter: selfPath(), remove: remove)
    if new == (old ?? .object([])) { print(remove ? "No Spotter hooks in \(url.path)." : "Already set up in \(url.path)."); exit(0) }
    print("\(remove ? "Take out of" : "Add to") \(url.path), for \(Setup.events(agent).joined(separator: ", ")):")
    print("  \(selfPath()) hook \(agent)\(agent == "copilot-cli" ? " EVENT" : "")")
    if !yes {
        print("Go ahead? [y/N] ", terminator: "")
        guard readLine()?.lowercased().hasPrefix("y") == true else { print("Nothing changed."); exit(0) }
    }
    do { try Setup.write(new, to: url) } catch { fail("\(error)") }
    print(remove ? "Done." : "Done. New \(agent) sessions show up in Spotter.")
case "mcp":
    // read-only: never makes the folder, writes the order back or runs a source
    let store = SpotterStore(readOnly: true)
    while let line = readLine() {
        guard !line.allSatisfy(\.isWhitespace), let out = MCP.handle(line, store: store) else { continue }
        print(out)
        fflush(stdout)
    }
case "hook":
    // never get in the agent's way: no output and exit 0 unless there is an answer to give
    guard args.count == 2 || args.count == 3 else { exit(0) }
    let input = FileHandle.standardInput.readData(ofLength: 4 << 20)
    let out = Agents.hook(agent: args[1], event: args.count == 3 ? args[2] : nil, input: input)
    if !out.isEmpty { print(out) }
case "__supervise":
    guard args.count == 3 else { exit(2) }
    Jobs.supervise(args[1], in: URL(fileURLWithPath: args[2]))
case "version", "--version":
    print("spotter \(Updates.current)")
case nil, "help", "-h", "--help":
    print(usage, terminator: "")
default:
    fail("unknown command \(args[0])\n\n\(usage)")
}

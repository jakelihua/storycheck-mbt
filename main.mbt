///|
#derive(FromJson)
struct Story {
  start : String
  nodes : Map[String, Array[String]]
  endings : Array[String]
}

///|
fn analyze(
  raw : String,
  mode~ : String = "",
  details~ : Array[String] = [],
) -> Array[String] raise {
  let s : Story = @json.from_json(@json.parse(raw, reject_duplicate_keys=true))
  let issues : Array[String] = []
  let rev : Map[String, Array[String]] = Map([])
  for id in s.nodes.keys() {
    rev[id] = []
  }
  if !s.nodes.contains(s.start) {
    issues.push("BAD_START " + s.start)
  }
  let good : Map[String, Bool] = Map([])
  let back : Array[String] = []
  let declared : Map[String, Bool] = Map([])
  for e in s.endings {
    if declared.contains(e) {
      issues.push("DUPLICATE_END " + e)
      continue
    }
    declared[e] = true
    if !s.nodes.contains(e) {
      issues.push("MISSING_END " + e)
    } else if s.nodes[e].length() > 0 {
      issues.push("END_HAS_CHOICES " + e)
    } else if !good.contains(e) {
      good[e] = true
      back.push(e)
    }
  }
  for id, choices in s.nodes {
    let seen : Map[String, Bool] = Map([])
    for dest in choices {
      if seen.contains(dest) {
        issues.push("DUPLICATE_CHOICE " + id + " -> " + dest)
        continue
      }
      seen[dest] = true
      if rev.contains(dest) {
        rev[dest].push(id)
      } else {
        issues.push("BROKEN_LINK " + id + " -> " + dest)
      }
    }
  }
  if !s.nodes.contains(s.start) {
    return issues
  }
  // Reverse reachability marks every node with at least one valid exit.
  for i = 0; i < back.length(); i = i + 1 {
    for prev in rev[back[i]] {
      if !good.contains(prev) {
        good[prev] = true
        back.push(prev)
      }
    }
  }
  // The first predecessor found by BFS gives a shortest reproduction path.
  let parent : Map[String, String] = Map([])
  parent[s.start] = s.start
  let queue = [s.start]
  for i = 0; i < queue.length(); i = i + 1 {
    let here = queue[i]
    for dest in s.nodes[here] {
      if s.nodes.contains(dest) && !parent.contains(dest) {
        parent[dest] = here
        queue.push(dest)
      }
    }
  }
  for id, choices in s.nodes {
    if !parent.contains(id) {
      issues.push(
        (if declared.contains(id) {
          "UNREACHABLE_END "
        } else {
          "UNREACHABLE "
        }) +
        id,
      )
    } else if !good.contains(id) ||
      (mode == "--paths" && declared.contains(id) && choices.is_empty()) {
      let mut cursor = id
      let route = [id]
      while cursor != s.start {
        cursor = parent[cursor]
        route.push(cursor)
      }
      route.rev_in_place()
      if good.contains(id) {
        details.push("ENDING " + route.join(" -> "))
        continue
      }
      issues.push(
        (if choices.is_empty() { "DEAD_END " } else { "NO_EXIT " }) +
        route.join(" -> "),
      )
    }
  }
  if mode == "--cycles" {
    let visited : Map[String, Bool] = Map([])
    let active : Map[String, Int32] = Map([])
    for root in queue {
      if visited.contains(root) || good.contains(root) {
        continue
      }
      let stack = [root]
      let next = [0]
      visited[root] = true
      active[root] = 0
      while !stack.is_empty() {
        let i = stack.length() - 1
        let v = stack[i]
        if next[i] == s.nodes[v].length() {
          active[v] = -1
          ignore(stack.pop())
          ignore(next.pop())
          continue
        }
        let w = s.nodes[v][next[i]]
        next[i] += 1
        if !parent.contains(w) || good.contains(w) {
          continue
        }
        if !visited.contains(w) {
          active[w] = stack.length()
          visited[w] = true
          stack.push(w)
          next.push(0)
        } else if active[w] >= 0 {
          let path = []
          for j = active[w]; j <= i; j = j + 1 {
            path.push(stack[j])
          }
          path.push(w)
          details.push("CYCLE " + path.join(" -> "))
        }
      }
    }
  }
  if mode == "--stats" {
    let mut trapped = 0
    let mut wins = 0
    let mut total = 0
    for id in s.nodes.keys() {
      total += 1
      if parent.contains(id) {
        if !good.contains(id) {
          trapped += 1
        } else if declared.contains(id) && s.nodes[id].is_empty() {
          wins += 1
        }
      }
    }
    details.push(
      "REACHABLE \{queue.length()}/\{total} ENDINGS \{wins} TRAPPED \{trapped}",
    )
  }
  if mode == "--dot" && issues.is_empty() {
    details.push("digraph story {")
    for id, choices in s.nodes {
      let key = Json::string(id).stringify()
      let shape = if declared.contains(id) { "doublecircle" } else { "box" }
      let color = if id == s.start { "blue" } else { "black" }
      details.push("  " + key + " [shape=" + shape + ",color=" + color + "];")
      for dest in choices {
        details.push("  " + key + " -> " + Json::string(dest).stringify() + ";")
      }
    }
    details.push("}")
  }
  issues
}

///|
fn report_json(report : Array[String]) -> String {
  Json::array(report.map(fn(s) { Json::string(s) })).stringify()
}

///|
fn main {
  let args = @env.args()
  if args.length() >= 2 && ["--twee", "--twee-check"].contains(args[1]) {
    if args.length() != 3 && args.length() != 4 {
      println("Usage: --twee|--twee-check SOURCE [RULES_JSON]")
      @env.exit(2)
    }
    let (code, data) = @engine.run(
      args[1],
      args[2],
      10000,
      if args.length() == 4 {
        args[3]
      } else {
        "{}"
      },
    )
    println(data)
    @env.exit(code)
  }
  if args.length() >= 2 &&
    ["--states", "--generate", "--replay"].contains(args[1]) {
    let required = if args[1] == "--replay" { 4 } else { 3 }
    if args.length() != required && args.length() != required + 1 {
      println(
        "Usage: --states|--generate STORY [LIMIT] or --replay STORY SUITE [LIMIT]",
      )
      @env.exit(2)
    }
    let limit : Int32 = if args.length() == required {
      10000
    } else if args[required].contains_any(chars=".eE") {
      0
    } else {
      @json.from_json(@json.parse(args[required])) catch {
        _ => 0
      }
    }
    let (code, output) = @engine.run(
      args[1],
      args[2],
      limit,
      if required == 4 {
        args[3]
      } else {
        ""
      },
    )
    println(output)
    @env.exit(code)
  }
  let mode = if args.length() == 3 { args[1] } else { "" }
  let json = mode == "--json"
  let details : Array[String] = []
  if args.length() != 2 &&
    !json &&
    mode != "--stats" &&
    mode != "--dot" &&
    mode != "--cycles" &&
    mode != "--paths" {
    println(
      "Usage: moon run . -- [--json|--stats|--dot|--cycles|--paths] '<story JSON>'",
    )
    @env.exit(2)
  }
  let report = analyze(args[args.length() - 1], mode~, details~) catch {
    err => {
      let msg = "INVALID_JSON " + err.to_string()
      println(if json { report_json([msg]) } else { msg })
      @env.exit(2)
    }
  }
  for detail in details {
    println(detail)
  }
  if json {
    println(report_json(report))
    if !report.is_empty() {
      @env.exit(1)
    }
  } else if report.is_empty() {
    if mode != "--dot" {
      println("OK")
    }
  } else {
    for line in report {
      println(line)
    }
    @env.exit(1)
  }
}

///|
/// One assertion per reachable state, with shared path prefixes.
#derive(FromJson, ToJson)
pub struct Checkpoint {
  parent : Int32
  via : String
  node : String
  ending : Bool
}

///|
#derive(FromJson, ToJson)
pub struct Suite {
  version : Int32
  checks : Array[Checkpoint]
}

///|
/// Regression intent: each recorded choice prefix must still reach the named
/// node and allow completion. Losing prefixes deliberately fail until repaired.
pub fn generate(report : Report) -> Suite raise {
  if report.status == "UNKNOWN" {
    fail("incomplete exploration")
  }
  let checks : Array[Checkpoint] = report.states.map(fn(s) {
    {
      parent: s.parent,
      via: s.via,
      node: s.node,
      ending: s.outcome == "ENDING",
    }
  })
  { version: 1, checks, }
}

///|
#derive(ToJson)
pub struct Replay {
  status : String
  checked : Int32
  failures : Array[(Int32, String)]
}

///|
/// Execute the original actions against a fresh graph; BFS indices may have changed.
pub fn replay(
  raw : String,
  tests : String,
  limit~ : Int32 = 10000,
) -> Replay raise {
  let data = @json.parse(tests, reject_duplicate_keys=true)
  let suite : Suite = @json.from_json(data)
  fields(data, ["version", "checks"], "suite")
  guard data is Object(obj) && obj["checks"] is Array(entries) else {
    fail("missing checks")
  }
  if suite.version != 1 ||
    suite.checks.is_empty() ||
    suite.checks.length() > 100000 {
    fail("invalid suite")
  }
  for i, t in suite.checks {
    fields(entries[i], ["parent", "via", "node", "ending"], "checkpoint")
    if (i == 0 && (t.parent != -1 || t.via != "")) ||
      (i > 0 && (t.parent < 0 || t.parent >= i || t.via == "")) {
      fail("bad parent or choice at checkpoint \{i}")
    }
  }
  let result = search(raw, limit)
  if result.report.status == "UNKNOWN" {
    return { status: "UNKNOWN", checked: 0, failures: [], }
  }
  let states = result.report.states
  let actual = []
  let failures = []
  let by_id : Map[(String, String), Choice] = Map([])
  for node, choices in result.model.nodes {
    for c in choices {
      by_id[(node, c.id)] = c
    }
  }
  for i, t in suite.checks {
    let mut dest = 0
    if i > 0 {
      let parent = actual[t.parent]
      if parent < 0 {
        actual.push(-1)
        failures.push((i, "BROKEN_PREFIX"))
        continue
      }
      let prev = states[parent]
      guard by_id.get((prev.node, t.via)) is Some(c) &&
        blocked(c, prev.values) is None else {
        actual.push(-1)
        failures.push((i, "CHOICE_UNAVAILABLE"))
        continue
      }
      let values = advance(result.model, c, prev.values)
      dest = result.ids[key_of(c.to, values, result.names)]
    }
    let s = states[dest]
    if s.node != t.node || (s.outcome == "ENDING") != t.ending {
      failures.push((i, "NODE_CHANGED"))
      actual.push(-1)
    } else {
      actual.push(dest)
      if s.outcome != "SAFE" && s.outcome != "ENDING" {
        failures.push((i, s.outcome))
      }
    }
  }
  {
    status: if failures.is_empty() {
      "OK"
    } else {
      "ISSUES"
    },
    checked: actual.length(),
    failures,
  }
}

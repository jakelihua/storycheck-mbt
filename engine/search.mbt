///|
/// Index in states doubles as a replay checkpoint. parent=-1 marks the start.
#derive(ToJson)
pub struct State {
  node : String
  values : Map[String, Int32]
  parent : Int32
  via : String
  outcome : String
  blocked : Array[String]
}

///|
/// On UNKNOWN no negative claim is made, even about unseen endings.
#derive(ToJson)
pub struct Report {
  status : String
  limit : Int32
  reason : String
  states : Array[State]
  transitions : Int32
  trapped : Int32
  unseen : Array[String]
  witness : Array[Int32]
  continuation : Array[(String, Int32)]
}

///|
priv struct Position {
  node : String
  values : Map[String, Int32]
  parent : Int32
  via : String
  reverse : Array[Int32]
  blocked : Array[String]
  mut first : (String, Int32)?
  mut good : Bool
}

///|
fn position(
  node : String,
  values : Map[String, Int32],
  parent : Int32,
  via : String,
) -> Position {
  {
    node,
    values,
    parent,
    via,
    reverse: [],
    blocked: [],
    first: None,
    good: false,
  }
}

///|
/// Keep immutable coordinate vectors as keys, independent of map iteration at each update.
fn key_of(
  node : String,
  values : Map[String, Int32],
  names : Array[String],
) -> (String, Array[Int32]) {
  (node, names.map(fn(k) { values[k] }))
}

///|
priv struct Search {
  model : Model
  names : Array[String]
  ids : Map[(String, Array[Int32]), Int32]
  report : Report
}

///|
/// BFS interns states on enqueue. Only the first incoming edge becomes the replay parent.
fn search(raw : String, limit : Int32) -> Search raise {
  if limit < 1 || limit > 100000 {
    fail("limit must be 1..100000")
  }
  let model = parse_model(raw)
  let initial : Map[String, Int32] = Map([])
  for k, spec in model.variables {
    initial[k] = spec.1
  }
  let names = model.variables.keys().to_array()
  let ids = Map([(key_of(model.start, initial, names), 0)])
  let positions = [position(model.start, initial, -1, "")]
  let mut transitions = 0
  let mut examined = 0
  let mut reason = ""
  let reached : Map[String, Bool] = Map([])
  for i = 0; i < positions.length() && reason == ""; i = i + 1 {
    let here = positions[i]
    reached[here.node] = true
    for c in model.nodes[here.node] {
      if examined >= 1000000 {
        reason = "CHOICE_LIMIT"
        break
      }
      examined += 1
      if blocked(c, here.values) is Some(msg) {
        if here.blocked.length() < 8 {
          here.blocked.push(msg)
        }
        continue
      }
      let values = advance(model, c, here.values)
      let key = key_of(c.to, values, names)
      if !ids.contains(key) {
        if positions.length() >= limit {
          reason = "STATE_LIMIT"
          break
        }
        ids[key] = positions.length()
        positions.push(position(c.to, values, i, c.id))
      }
      let dest = ids[key]
      positions[dest].reverse.push(i)
      if here.first is None {
        here.first = Some((c.id, dest))
      }
      transitions += 1
    }
  }
  let complete = reason == ""
  let unseen = []
  let ends : Map[String, Bool] = Map([])
  for e in model.endings {
    ends[e] = true
  }
  if complete {
    for node in model.nodes.keys() {
      if !reached.contains(node) {
        unseen.push(node)
      }
    }
    let queue = []
    for i, p in positions {
      if ends.contains(p.node) {
        p.good = true
        queue.push(i)
      }
    }
    for i = 0; i < queue.length(); i = i + 1 {
      for j in positions[queue[i]].reverse {
        if !positions[j].good {
          positions[j].good = true
          queue.push(j)
        }
      }
    }
  }
  let states : Array[State] = []
  let witness = []
  let continuation = []
  let mut trapped = 0
  for i, p in positions {
    let outcome = if !complete {
      "UNKNOWN"
    } else if ends.contains(p.node) {
      "ENDING"
    } else if p.good {
      "SAFE"
    } else {
      trapped += 1
      if trapped == 1 {
        let mut j = i
        while j >= 0 {
          witness.push(j)
          j = positions[j].parent
        }
        witness.rev_in_place()
        // The losing region is forward closed. Walk to a sink or a repeated state.
        let visited : Map[Int32, Bool] = Map([])
        j = i
        while !visited.contains(j) {
          visited[j] = true
          guard positions[j].first is Some(edge) else { break }
          continuation.push(edge)
          j = edge.1
        }
      }
      if p.first is None {
        "DEAD_END"
      } else {
        "NO_EXIT"
      }
    }
    states.push({
      node: p.node,
      values: p.values,
      parent: p.parent,
      via: p.via,
      outcome,
      blocked: p.blocked,
    })
  }
  let status = if !complete {
    "UNKNOWN"
  } else if trapped > 0 || !unseen.is_empty() {
    "ISSUES"
  } else {
    "OK"
  }
  {
    model,
    names,
    ids,
    report: {
      status,
      limit,
      reason,
      states,
      transitions,
      trapped,
      unseen,
      witness,
      continuation,
    },
  }
}

///|
/// Determine whether every reachable state has at least one path to a declared ending.
pub fn check(raw : String, limit~ : Int32 = 10000) -> Report raise {
  search(raw, limit).report
}

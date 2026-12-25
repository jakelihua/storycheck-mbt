///|
/// A guard is (variable, comparison, constant). All guards must hold.
#derive(FromJson)
priv struct Choice {
  id : String
  to : String
  when : Array[(String, String, Int32)]?
  set : Map[String, Int32]?
  add : Map[String, Int32]?
}

///|
#derive(FromJson)
priv struct Model {
  start : String
  variables : Map[String, (Int32, Int32, Int32)]
  nodes : Map[String, Array[Choice]]
  endings : Array[String]
}

///|
fn fields(
  value : Json,
  allowed : Array[String],
  location : String,
) -> Unit raise {
  guard value is Object(obj) else { fail("object required at " + location) }
  for k, v in obj {
    if !allowed.contains(k) || v == Json::null() {
      fail("unexpected or null field " + location + "." + k)
    }
  }
}

///|
fn parse_model(raw : String) -> Model raise {
  let data = decode(raw)
  fields(data, ["start", "nodes", "endings", "variables"], "$")
  let model : Model = @json.from_json(data)
  if !model.nodes.contains(model.start) {
    fail("unknown start " + model.start)
  }
  if model.variables.length() > 64 {
    fail("at most 64 variables")
  }
  for name, spec in model.variables {
    let (lo, initial, hi) = spec
    if name == "" ||
      lo < -1000000000 ||
      hi > 1000000000 ||
      lo > initial ||
      initial > hi {
      fail("invalid [min,initial,max] for " + name)
    }
  }
  let ends : Map[String, Bool] = Map([])
  for e in model.endings {
    if ends.contains(e) ||
      !model.nodes.contains(e) ||
      !model.nodes[e].is_empty() {
      fail("duplicate, missing or nonterminal ending " + e)
    }
    ends[e] = true
  }
  guard data is Object(root) && root["nodes"] is Object(nodes) else {
    fail("nodes required")
  }
  for name, choices in model.nodes {
    if name == "" {
      fail("empty node name")
    }
    guard nodes[name] is Array(edges) else { fail("array required at " + name) }
    let seen : Map[String, Bool] = Map([])
    for i, c in choices {
      let loc = name + "/" + c.id
      fields(edges[i], ["id", "to", "when", "set", "add"], loc)
      if c.id == "" || seen.contains(c.id) || !model.nodes.contains(c.to) {
        fail("invalid id or destination at " + loc)
      }
      seen[c.id] = true
      for g in c.when.unwrap_or([]) {
        let (k, op, _) = g
        if !model.variables.contains(k) ||
          !["==", "!=", ">", ">=", "<", "<="].contains(op) {
          fail("invalid guard " + k + " " + op + " at " + loc)
        }
      }
      for k, v in c.set.unwrap_or(Map([])) {
        guard model.variables.get(k) is Some((lo, _, hi)) && lo <= v && v <= hi else {
          fail("invalid assignment " + k + " at " + loc)
        }
      }
      for k, v in c.add.unwrap_or(Map([])) {
        if !model.variables.contains(k) ||
          c.set.unwrap_or(Map([])).contains(k) ||
          v < -1000000000 ||
          v > 1000000000 {
          fail("invalid or conflicting increment " + k + " at " + loc)
        }
      }
    }
  }
  model
}

///|
fn blocked(c : Choice, values : Map[String, Int32]) -> String? {
  for guard_expr in c.when.unwrap_or([]) {
    let (k, op, n) = guard_expr
    let x = values[k]
    let pass = match op {
      "==" => x == n
      "!=" => x != n
      ">" => x > n
      ">=" => x >= n
      "<" => x < n
      _ => x <= n
    }
    if !pass {
      return Some("\{c.id} · \{k} = \{x} (requires \{op} \{n})")
    }
  }
  None
}

///|
fn advance(
  m : Model,
  c : Choice,
  values : Map[String, Int32],
) -> Map[String, Int32] {
  let next = values.copy()
  for k, v in c.set.unwrap_or(Map([])) {
    next[k] = v
  }
  for k, v in c.add.unwrap_or(Map([])) {
    let (lo, _, hi) = m.variables[k]
    next[k] = (values[k] + v).clamp(min=lo, max=hi)
  }
  next
}

///|
/// Check the original spelling before conversion to Int. A fractional literal
/// can otherwise round to an integer (or underflow to zero) in binary64.
fn integer_literals(v : Json) -> Unit raise {
  match v {
    Number(_, repr=Some(s)) =>
      if s.contains_any(chars=".eE") {
        fail("use integer literals only: " + s)
      }
    Object(obj) =>
      for child in obj.values() {
        integer_literals(child)
      }
    Array(items) =>
      for child in items {
        integer_literals(child)
      }
    _ => ()
  }
}

///|
fn decode(raw : String) -> Json raise {
  let v = @json.parse(
    raw,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  )
  integer_literals(v)
  v
}

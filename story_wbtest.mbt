///|
test "terminal start" {
  let report = analyze(
    "{\"start\":\"a\",\"nodes\":{\"a\":[]},\"endings\":[\"a\"]}",
  )
  assert_eq(report, [])
}

///|
test "exit from loop" {
  let report = analyze(
    "{\"start\":\"a\",\"nodes\":{\"a\":[\"b\"],\"b\":[\"a\",\"z\"],\"z\":[]},\"endings\":[\"z\"]}",
  )
  assert_eq(report, [])
}

///|
test "closed loop" {
  let report = analyze(
    "{\"start\":\"a\",\"nodes\":{\"a\":[\"a\"]},\"endings\":[]}",
  )
  assert_eq(report, ["NO_EXIT a"])
}

///|
test "broken" {
  let report = analyze(
    "{\"start\":\"a\",\"nodes\":{\"a\":[\"z\",\"b\"],\"z\":[]},\"endings\":[\"z\"]}",
  )
  assert_eq(report, ["BROKEN_LINK a -> b"])
}

///|
test "unreachable" {
  let report = analyze(
    "{\"start\":\"a\",\"nodes\":{\"a\":[],\"b\":[],\"c\":[]},\"endings\":[\"a\",\"b\"]}",
  )
  assert_eq(report, ["UNREACHABLE_END b", "UNREACHABLE c"])
}

///|
test "bad start" {
  let report = analyze(
    "{\"start\":\"a\",\"nodes\":{\"b\":[]},\"endings\":[\"b\"]}",
  )
  assert_eq(report, ["BAD_START a"])
}

///|
test "missing ending" {
  let report = analyze(
    "{\"start\":\"a\",\"nodes\":{\"a\":[]},\"endings\":[\"b\"]}",
  )
  assert_eq(report, ["MISSING_END b", "DEAD_END a"])
}

///|
test "invalid terminal" {
  let report = analyze(
    "{\"start\":\"a\",\"nodes\":{\"a\":[\"b\"],\"b\":[]},\"endings\":[\"a\",\"b\"]}",
  )
  assert_eq(report, ["END_HAS_CHOICES a"])
}

///|
test "shortest route" {
  let report = analyze(
    "{\"start\":\"a\",\"nodes\":{\"a\":[\"b\",\"c\",\"z\"],\"b\":[\"c\"],\"c\":[],\"z\":[]},\"endings\":[\"z\"]}",
  )
  assert_eq(report, ["NO_EXIT a -> b", "DEAD_END a -> c"])
}

///|
test "duplicate declarations" {
  assert_eq(
    analyze(
      "{\"start\":\"a\",\"nodes\":{\"a\":[\"b\",\"b\"],\"b\":[]},\"endings\":[\"b\",\"b\"]}",
    ),
    ["DUPLICATE_END b", "DUPLICATE_CHOICE a -> b"],
  )
}

///|
test "structural errors without entry" {
  assert_eq(
    analyze("{\"start\":\"x\",\"nodes\":{\"a\":[\"z\"]},\"endings\":[\"y\"]}"),
    ["BAD_START x", "MISSING_END y", "BROKEN_LINK a -> z"],
  )
}

///|
test "round trip escaped diagnostics" {
  let lines = ["broken \"choice\"", "换\n行"]
  let parsed : Array[String] = @json.from_json(@json.parse(report_json(lines)))
  assert_eq(lines, parsed)
}

///|
test "shortest playable ending" {
  let details = []
  let issues = analyze(
    "{\"start\":\"a\",\"nodes\":{\"a\":[\"b\",\"z\"],\"b\":[\"z\"],\"z\":[]},\"endings\":[\"z\"]}",
    mode="--paths",
    details~,
  )
  assert_eq(issues, [])
  assert_eq(details, ["ENDING a -> z"])
}

///|
test "measure partial coverage" {
  let details = []
  let _ = analyze(
    "{\"start\":\"a\",\"nodes\":{\"a\":[\"b\",\"z\"],\"b\":[\"b\"],\"z\":[],\"u\":[]},\"endings\":[\"z\",\"u\"]}",
    mode="--stats",
    details~,
  )
  assert_eq(details, ["REACHABLE 3/4 ENDINGS 1 TRAPPED 1"])
}

///|
test "graphviz quoting and terminal marker" {
  let details = []
  let _ = analyze(
    "{\"start\":\"a\",\"nodes\":{\"a\":[\"b\"],\"b\":[]},\"endings\":[\"b\"]}",
    mode="--dot",
    details~,
  )
  assert_eq(details, [
    "digraph story {", "  \"a\" [shape=box,color=blue];", "  \"a\" -> \"b\";", "  \"b\" [shape=doublecircle,color=black];",
    "}",
  ])
}

///|
test "exclude upstream and escapable loops" {
  let details = []
  let _ = analyze(
    "{\"start\":\"a\",\"nodes\":{\"a\":[\"a\",\"b\",\"z\"],\"b\":[\"c\"],\"c\":[\"b\"],\"z\":[]},\"endings\":[\"z\"]}",
    mode="--cycles",
    details~,
  )
  assert_eq(details, ["CYCLE b -> c -> b"])
}

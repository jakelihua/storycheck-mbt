///|
let fork =
  #|{"start":"s","variables":{"x":[0,0,1]},"nodes":{
  #|"s":[{"id":"long","to":"a"},{"id":"fast","to":"d"},{"id":"key","to":"d","set":{"x":1}}],
  #|"a":[{"id":"go","to":"d"}],"d":[{"id":"exit","to":"z","when":[["x","==",1]]}],"z":[]},
  #|"endings":["z"]}

///|
test "same node different futures, shortest losing prefix beats earlier long route" {
  let r = @engine.check(fork)
  assert_eq(r.states.length(), 5)
  assert_eq(r.trapped, 2)
  assert_eq(r.witness, [0, 1])
  assert_eq(r.states[2].via, "fast")
  assert_eq(r.states[2].outcome, "DEAD_END")
  assert_eq(r.states[3].outcome, "SAFE")
  assert_eq(r.states[2].blocked.length(), 1)
  assert_eq(r.continuation, [("go", 2)])
}

///|
test "a failed checkpoint records a regression, including upstream traps" {
  let suite = @json.to_json(@engine.generate(@engine.check(fork))).stringify()
  let res = @engine.replay(fork, suite)
  assert_eq(res.failures, [(1, "NO_EXIT"), (2, "DEAD_END")])
  assert_eq(res.checked, 5)
  assert_eq(@engine.replay(fork, suite, limit=2).status, "UNKNOWN")
}

///|
test "limit includes start, exact fits pass, cutoff makes no negative claims" {
  let r = @engine.check(fork, limit=4)
  assert_eq(r.status, "UNKNOWN")
  assert_eq(r.reason, "STATE_LIMIT")
  assert_eq(r.trapped, 0)
  assert_eq(r.unseen, [])
  assert_eq(r.witness, [])
  assert_eq(@engine.check(fork, limit=5).status, "ISSUES")
  assert_eq(@engine.run("--generate", fork, 1, "").0, 3)
  assert_eq(@engine.run("--states", fork, 0, "").0, 2)
  assert_eq(@engine.run("--states", fork, 100001, "").0, 2)
}

///|
test "saturation and a loop with a way out" {
  let raw =
    #|{"start":"a","variables":{"x":[-1,0,2]},"endings":["e"],"nodes":{
    #|"a":[{"id":"more","to":"a","add":{"x":1000000000}},{"id":"less","to":"a","add":{"x":-1000000000}},
    #|{"id":"end","to":"e","when":[["x",">",0],["x","!=",1],["x","<=",2],["x","<",3],["x",">=",2]]}],"e":[]}}
  let r = @engine.check(raw)
  assert_eq(r.status, "OK")
  assert_eq(r.states.length(), 4)
  assert_eq(r.states[2].values["x"], -1)
  assert_eq(r.transitions, 7)
}

///|
test "terminal entry and unreachable node are distinct" {
  let raw =
    #|{"start":"a","nodes":{"a":[],"b":[]},"variables":{},"endings":["a","b"]}
  let r = @engine.check(raw)
  assert_eq(r.unseen, ["b"])
  assert_eq(r.status, "ISSUES")
  assert_eq(r.trapped, 0)
}

///|
test "closed loop certificate ends at the repeated state" {
  let raw =
    #|{"start":"a","nodes":{"a":[{"id":"again","to":"a"}]},"variables":{},"endings":[]}
  let r = @engine.check(raw, limit=1)
  assert_eq(r.witness, [0])
  assert_eq(r.continuation, [("again", 0)])
}

///|
test "reject invalid transitions even when not visited" {
  for
    edge in [
      (
        #|{"id":"e","to":"x"}
      ),
      (
        #|{"id":"e","to":"s","whne":[]}
      ),
      (
        #|{"id":"e","to":"s","when":null}
      ),
      (
        #|{"id":"e","to":"s","when":[["y","==",1]]}
      ),
      (
        #|{"id":"e","to":"s","when":[["x","=",1]]}
      ),
      (
        #|{"id":"e","to":"s","set":{"x":2}}
      ),
      (
        #|{"id":"e","to":"s","add":{"x":1},"set":{"x":0}}
      ),
      (
        #|{"id":"e","to":"s","add":{"x":1.1}}
      ),
      (
        #|{"id":"e","to":"s","add":{"x":1000000001}}
      ),
      (
        #|{"id":"e","to":"s","add":{"x":0,"x":1}}
      ),
      (
        #|{"id":"e","to":"s"},{"id":"e","to":"a"}
      ),
    ] {
    let raw =
      $|{"start":"s","variables":{"x":[0,0,1]},"nodes":{"s":[],"a":[\{edge}]},"endings":["s"]}
    assert_eq(@engine.run("--states", raw, 99, "").0, 2)
  }
}

///|
test "malformed replay parent never indexes an invalid position" {
  let bad =
    #|{"version":1,"checks":[{"parent":0,"via":"","node":"s","ending":false}]}
  assert_eq(@engine.run("--replay", fork, 99, bad).0, 2)
}

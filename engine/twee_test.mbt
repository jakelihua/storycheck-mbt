///|
test "literal links, tag endings, source locations and Unicode" {
  let source =
    #|:: StoryTitle
    #|海岸
    #|:: StoryData
    #|{"format":"SugarCube","start":"船","zoom":0.5}
    #|:: 船 [shore] {"position":"0,0"}
    #|[[上岸->岛]] 或 [[岛<-游过去]]
    #|:: 岛
    #|[[回去|船]] [[家]]
    #|:: 家 [ending]
  let p = @engine.import_twee(
    "\uFEFF" + source.replace_all(old="\n", new="\r\n"),
  )
  assert_eq(p.lines["船"], 5)
  assert_eq(p.links.length(), 4)
  assert_eq(p.links[1].id, "游过去")
  assert_eq(p.links[1].to, "岛")
  assert_eq(p.links[3].line, 8)
  assert_eq(p.leaves, ["家"])
  assert_eq(@engine.check(p.model.stringify()).status, "OK")
}

///|
test "unmarked leaf requires a decision, no implicit successful terminal" {
  let src = ":: Start\n[[Exit]]\n:: Exit"
  let p = @engine.import_twee(src)
  assert_true(p.notices.contains("NO_DECLARED_ENDINGS"))
  assert_eq(@engine.run("--twee", src, 2, "").0, 0)
  assert_eq(@engine.run("--twee-check", src, 2, "").0, 2)
  let config =
    #|{"endings":["Exit"]}
  assert_eq(@engine.run("--twee-check", src, 2, config).0, 0)
  assert_eq(@engine.run("--twee-check", src, 1, config).0, 3)
}

///|
test "one link-only route is a dead end with the supplied state rules" {
  let src = ":: Start\n[[skip|Door]][[buy|Door]]\n:: Door\n[[Exit]]\n:: Exit [ending]"
  let rules =
    #|{"variables":{"ticket":[0,0,1]},"rules":[
    #|{"from":"Start","id":"buy","to":"Door","add":{"ticket":1}},
    #|{"from":"Door","id":"Exit","to":"Exit","when":[["ticket","==",1]]}]}
  let p = @engine.import_twee(src, overlay=rules)
  let r = @engine.check(p.model.stringify())
  assert_eq(r.trapped, 1)
  assert_eq(r.states[r.witness[1]].via, "skip")
  assert_eq(r.states[r.witness[1]].outcome, "DEAD_END")
  assert_eq(@engine.run("--twee-check", src, 10, "").0, 0)
  assert_eq(@engine.run("--twee-check", src, 10, rules).0, 1)
}

///|
test "stale, duplicated and misspelled overlays never drop constraints" {
  let src = ":: Start\n[[End]]\n:: End [ending]"
  for
    bad in [
      (
        #|{"rules":[{"from":"Start","id":"End","to":"Old"}]}
      ),
      (
        #|{"rules":[{"from":"Start","id":"End","to":"End"},{"from":"Start","id":"End","to":"End"}]}
      ),
      (
        #|{"rules":[{"from":"Start","id":"End","to":"End","whne":[]}]}
      ),
      (
        #|{"rules":[{"from":"Start","id":"End","to":"End","add":{"missing":1}}]}
      ),
      (
        #|{"endings":["End"]}
      ),
      (
        #|{"variables":{"x":[0,1e-400,1]}}
      ),
      (
        #|{"rules":[],"rules":[]}
      ),
    ] {
    assert_eq(@engine.run("--twee", src, 10, bad).0, 2)
  }
}

///|
test "diagnostics carry real line numbers" {
  let (_, msg) = @engine.run("--twee", ":: Start\nhello\n[[absent]]", 1, "")
  assert_true(msg.contains("line 3: broken link"))
  let (_, other) = @engine.run("--twee", ":: Start\n\n:: Start", 1, "")
  assert_true(other.contains("line 3: duplicate"))
}

///|
test "unsupported constructs rejected before analysis" {
  for
    text in [
      "[[A", "[[X]][[X]]", "[[missing]]", "[[d|X][x=1]]", "[[x|a|b]]", "[[x|$here]]",
      "[[x->https://example.org]]", "<<if true>>[[X]]<</if>>", "<script>go()</script>",
      "<div onclick='go()'>hello</div>", "<img data-passage='X'>", "<!-- [[X]] -->",
      ":: StoryInit", ":: More [widget]", ":: Broken [x", ":: StoryData\n{\"format\":\"Harlowe\"}",
    ] {
    assert_eq(
      @engine.run("--twee", ":: Start\n" + text + "\n:: X [ending]", 10, "").0,
      2,
    )
  }
}

///|
test "passive markup is noted and excluded from the extracted model" {
  let p = @engine.import_twee(
    ":: Start\n<div><img src='private-image'></div>[[End]]\n:: End [ending]",
  )
  assert_true(p.notices.contains("HTML_NOT_EVALUATED"))
  assert_false(p.model.stringify().contains("private-image"))
}

///|
test "bad section metadata and incomplete bindings cannot create a usable projection" {
  for
    src in [
      "preamble\n:: Start", ":: Start {oops}", ":: [ending]", ":: StoryData\n{\n:: Start",
      ":: StoryData\ntrue\n:: Start",
    ] {
    assert_eq(@engine.run("--twee", src, 10, "").0, 2)
  }
  let missing =
    #|{"rules":[{"from":"Start","id":"finish"}]}
  assert_eq(@engine.run("--twee", ":: Start", 1, missing).0, 2)
}

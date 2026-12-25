///|
/// Source reference to one literal wiki link. Lines start at 1.
#derive(ToJson)
pub struct LinkSite {
  passage : String
  id : String
  to : String
  line : Int32
}

///|
/// A link projection, never a verdict about execution in a story format.
#derive(ToJson)
pub struct Projection {
  model : Json
  lines : Map[String, Int32]
  links : Array[LinkSite]
  leaves : Array[String]
  notices : Array[String]
}

///|
priv struct Section {
  name : String
  tags : Array[String]
  line : Int32
  body : Array[String]
}

///|
fn header(raw : StringView, line : Int32) -> Section raise {
  let mut text = raw.trim()
  if text.split_once("{") is Some((left, right)) {
    let meta = @json.parse("{" + right.to_owned(), reject_duplicate_keys=true) catch {
      _ => fail("line \{line}: malformed passage metadata")
    }
    guard meta is Object(_) else {
      fail("line \{line}: metadata must be an object")
    }
    text = left.trim()
  }
  let tags = []
  if text.split_once("[") is Some((left, right)) {
    guard right.strip_suffix("]") is Some(list) &&
      !list.contains_any(chars="[]") else {
      fail("line \{line}: malformed passage tags")
    }
    for t in list.to_owned().replace_all(old="\t", new=" ").split(" ") {
      if !t.is_empty() {
        tags.push(t.to_owned())
      }
    }
    text = left.trim()
  }
  if text.is_empty() || text.contains_any(chars="[]{}\\") {
    fail("line \{line}: missing or unsupported passage name")
  }
  { name: text.to_owned(), tags, line, body: [], }
}

///|
fn sections(source : String) -> Array[Section] raise {
  let result : Array[Section] = []
  let seen : Map[String, Int32] = Map([])
  let mut number = 0
  let normalized = source
    .replace_all(old="\r\n", new="\n")
    .replace_all(old="\r", new="\n")
  for row in normalized.split("\n") {
    number += 1
    let text = if number == 1 {
      row.strip_prefix("\uFEFF").unwrap_or(row)
    } else {
      row
    }
    if text.strip_prefix("::") is Some(raw) {
      let item = header(raw, number)
      if seen.get(item.name) is Some(first) {
        fail(
          "line \{number}: duplicate passage \{item.name} (first at \{first})",
        )
      }
      result.push(item)
      seen[item.name] = number
    } else if result.last() is Some(current) {
      current.body.push(text.to_owned())
    } else if !text.trim().is_empty() {
      fail("line \{number}: expected :: passage")
    }
  }
  result
}

///|
fn parse_link(raw : StringView, line : Int32) -> (String, String) raise {
  let (label, dest) = if raw.split_once("->") is Some((a, b)) {
    (a, b)
  } else if raw.split_once("<-") is Some((a, b)) {
    (b, a)
  } else if raw.split_once("|") is Some((a, b)) {
    (a, b)
  } else {
    (raw, raw)
  }
  let id = label.trim()
  let target = dest.trim()
  for part in [id, target] {
    if part.is_empty() ||
      part.contains_any(chars="[]|$<>\\") ||
      part.contains("->") ||
      part.contains("<-") {
      fail("line \{line}: malformed, dynamic or ambiguous link")
    }
  }
  if target.has_prefix("_") ||
    target.contains("://") ||
    target.has_prefix("mailto:") {
    fail("line \{line}: expected a literal internal destination")
  }
  (id.to_owned(), target.to_owned())
}

///|
/// Recognize links only in plain text. Never evaluate JS, passage text or markup.
fn scan_line(
  text : String,
  name : String,
  line : Int32,
  sites : Array[LinkSite],
) -> Unit raise {
  let mut rest = text[:]
  while true {
    let pair = rest.split_once("[[")
    let prose = match pair {
      Some((s, _)) => s
      None => rest
    }
    if prose.contains_any(chars="[]\\") ||
      prose.contains("<<") ||
      prose.contains(">>") ||
      prose.contains("<!--") ||
      prose.contains("/*") ||
      prose.contains("%/") ||
      prose.contains("`") ||
      prose.contains("{{") ||
      prose.contains("$") ||
      prose.contains("(if:") ||
      prose.contains("(go-to:") {
      fail("line \{line}: unsupported markup in \{name}")
    }
    // Only allow passive div/img markup, without links embedded in attributes.
    let mut markup = prose
    while markup.split_once("<") is Some((_, tail)) {
      guard tail.split_once(">") is Some((tag, next)) &&
        (
          tag == "div" ||
          tag == "/div" ||
          tag.has_prefix("div ") ||
          tag.has_prefix("img ")
        ) &&
        !tag.contains("<") else {
        fail("line \{line}: unsupported HTML")
      }
      let lower = tag.to_owned().to_lower()
      if lower.contains("data-passage") ||
        lower.contains(" on") ||
        lower.contains("javascript:") {
        fail("line \{line}: active HTML is unsupported")
      }
      markup = next
    }
    guard pair is Some((_, tail)) else { break }
    guard tail.split_once("]]") is Some((body, next)) else {
      fail("line \{line}: unterminated link")
    }
    let (id, to) = parse_link(body, line)
    sites.push({ passage: name, id, to, line, })
    rest = next
  }
}

///|
/// Bind overlays by source, action AND target. A changed target must not silently
/// inherit a rule written for a different choice.
fn apply_rules(
  data : Json,
  edges : Map[(String, String), Map[String, Json]],
) -> Unit raise {
  guard data is Array(rules) else { fail("rules must be an array") }
  let used : Map[(String, String), Bool] = Map([])
  for i, value in rules {
    let where_ = "rules[\{i}]"
    fields(value, ["from", "id", "to", "when", "set", "add"], where_)
    guard value is Object(rule) &&
      rule.get("from") is Some(String(src)) &&
      rule.get("id") is Some(String(id)) &&
      rule.get("to") is Some(String(dest)) else {
      fail(where_ + " requires from, id, to")
    }
    let key = (src, id)
    guard edges.get(key) is Some(edge) &&
      edge["to"] == Json::string(dest) &&
      !used.contains(key) else {
      fail(
        where_ +
        " duplicate or stale binding: " +
        src +
        "/" +
        id +
        " -> " +
        dest,
      )
    }
    used[key] = true
    for k in ["when", "set", "add"] {
      if rule.get(k) is Some(v) {
        edge[k] = v
      }
    }
  }
}

///|
/// Import a literal-link subset of Twee 3 and an optional JSON rules file.
/// Endings must be explicit. Never infer success from a passage lacking choices.
pub fn import_twee(
  source : String,
  overlay~ : String = "{}",
) -> Projection raise {
  let config = decode(overlay)
  fields(config, ["variables", "endings", "rules"], "overlay")
  guard config is Object(options) else { fail("expected overlay object") }
  let nodes : Map[String, Array[Json]] = Map([])
  let lines = Map([])
  let sites : Array[LinkSite] = []
  let mut start = "Start"
  let tagged = []
  let mut html = false
  for p in sections(source) {
    if p.name == "StoryTitle" {
      continue
    }
    if p.name == "StoryData" {
      let meta = @json.parse(p.body.join("\n"), reject_duplicate_keys=true) catch {
        _ => fail("line \{p.line}: malformed StoryData")
      }
      guard meta is Object(obj) else { fail("StoryData must be an object") }
      if obj.get("start") is Some(s) {
        start = @json.from_json(s)
      }
      if obj.get("format") is Some(format) &&
        format != Json::string("SugarCube") {
        fail(
          "line \{p.line}: only SugarCube or unspecified format is supported",
        )
      }
      continue
    }
    if [
        "StoryInit", "StoryInterface", "PassageReady", "PassageDone", "PassageHeader",
        "PassageFooter", "StoryMenu", "StoryCaption", "StoryBanner", "StorySubtitle",
        "StoryAuthor", "StoryDisplayTitle", "StoryShare", "StorySettings", "StoryIncludes",
        "Story JavaScript", "Story Stylesheet",
      ].contains(p.name) {
      fail("line \{p.line}: unsupported special passage " + p.name)
    }
    for tag in p.tags {
      if ["script", "stylesheet", "widget", "init", "Twine.private"].contains(
          tag,
        ) {
        fail("line \{p.line}: unsupported passage tag " + tag)
      }
    }
    if p.tags.contains("ending") {
      tagged.push(p.name)
    }
    lines[p.name] = p.line
    nodes[p.name] = []
    for i, text in p.body {
      let line = p.line + i + 1
      if text.replace_all(old="<-", new="").contains("<") {
        html = true
      }
      scan_line(text, p.name, line, sites)
    }
  }
  let edges : Map[(String, String), Map[String, Json]] = Map([])
  for s in sites {
    if !nodes.contains(s.to) {
      fail("line \{s.line}: broken link \{s.passage} -> \{s.to}")
    }
    let key = (s.passage, s.id)
    if edges.contains(key) {
      fail("line \{s.line}: duplicate action \{s.id} in \{s.passage}")
    }
    let edge = Map([("id", Json::string(s.id)), ("to", Json::string(s.to))])
    edges[key] = edge
    nodes[s.passage].push(Json::object(edge))
  }
  if options.get("rules") is Some(value) {
    apply_rules(value, edges)
  }
  if options.contains("endings") && !tagged.is_empty() {
    fail("declare endings in tags or overlay, not both")
  }
  let endings : Array[String] = @json.from_json(
    options.get_or_default("endings", @json.to_json(tagged)),
  )
  let model : Json = {
    "start": Json::string(start),
    "variables": options.get_or_default("variables", Json::empty_object()),
    "nodes": @json.to_json(nodes),
    "endings": @json.to_json(endings),
  }
  ignore(parse_model(model.stringify()))
  let leaves = []
  for id, choices in nodes {
    if choices.is_empty() {
      leaves.push(id)
    }
  }
  let notices = ["LINK_PROJECTION"]
  if html {
    notices.push("HTML_NOT_EVALUATED")
  }
  if endings.is_empty() {
    notices.push("NO_DECLARED_ENDINGS")
  }
  { model, lines, links: sites, leaves, notices, }
}

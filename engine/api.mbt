///|
/// JSON protocol shared by shell, editor and browser. The first item is the exit code.
pub fn run(
  mode : String,
  raw : String,
  limit : Int32,
  tests : String,
) -> (Int32, String) {
  try {
    if mode == "--twee" || mode == "--twee-check" {
      let projection = import_twee(
        raw,
        overlay=if tests == "" { "{}" } else { tests },
      )
      if mode == "--twee" {
        return (0, @json.to_json(projection).stringify())
      }
      if projection.notices.contains("NO_DECLARED_ENDINGS") {
        fail("NO_DECLARED_ENDINGS: tag an ending or supply an endings array")
      }
      let result = check(projection.model.stringify(), limit~)
      let output : Json = {
        "status": Json::string(result.status),
        "projection": @json.to_json(projection),
        "report": @json.to_json(result),
      }
      return (status_code(result.status), output.stringify())
    }
    let (status, data) = if mode == "--replay" {
      let result = replay(raw, tests, limit~)
      (result.status, @json.to_json(result))
    } else {
      let report = check(raw, limit~)
      if mode == "--generate" && report.status != "UNKNOWN" {
        ("OK", @json.to_json(generate(report)))
      } else if mode == "--states" || mode == "--generate" {
        (report.status, @json.to_json(report))
      } else {
        fail("unknown mode")
      }
    }
    (status_code(status), data.stringify())
  } catch {
    err => {
      let msg : Json = {
        "status": "INVALID",
        "error": Json::string(err.to_string()),
      }
      (2, msg.stringify())
    }
  }
}

///|
fn status_code(status : String) -> Int32 {
  match status {
    "OK" => 0
    "ISSUES" => 1
    _ => 3
  }
}

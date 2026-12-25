///|
/// JSON protocol shared by shell, editor and browser. The first item is the exit code.
pub fn run(
  mode : String,
  raw : String,
  limit : Int32,
  tests : String,
) -> (Int32, String) {
  try {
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
    (
      match status {
        "OK" => 0
        "ISSUES" => 1
        _ => 3
      },
      data.stringify(),
    )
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

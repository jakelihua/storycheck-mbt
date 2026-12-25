///|
/// Stateless JS entry point. Keep story parsing and all decisions in MoonBit.
#export_name("analyze")
pub fn analyze(
  mode : String,
  raw : String,
  limit : Int32,
  tests : String,
) -> String {
  @engine.run(mode, raw, limit, tests).1
}

import Foundation
import JavaScriptCore

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
func read(_ path: String) throws -> String {
    try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
}
let context = JSContext()!
var failure: String?
context.exceptionHandler = { _, exception in failure = exception?.toString() ?? "JavaScript error" }
for file in ["Shared/Engine/engine.js", "Shared/Engine/native.js", "tools/schedule-suite.js"] {
    context.evaluateScript(try read(file))
    if let failure { print(failure); exit(1) }
}
context.setObject(try read("Shared/Engine/defaults.json"), forKeyedSubscript: "dailyTestDefaults" as NSString)
let result = context.evaluateScript("""
    var passed = 0;
    runDailySuite(N, dailyTestDefaults, function(condition, name) {
        if (!condition) throw new Error(name);
        passed++;
    });
    passed;
    """)
if let failure { print(failure); exit(1) }
guard let result, result.isNumber else { print("Missing result"); exit(1) }
print("JavaScriptCore: \(result.toInt32())/\(result.toInt32()) passed")

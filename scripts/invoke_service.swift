// Triggers the "Lexis Proofread" service exactly as the right-click menu does, without a human.
// Usage: swift scripts/invoke_service.swift "text to proofread"
import AppKit

let text = CommandLine.arguments.dropFirst().joined(separator: " ")
let pb = NSPasteboard(name: NSPasteboard.Name("LexisServiceTest"))
pb.clearContents()
pb.setString(text.isEmpty ? "I has teh cat." : text, forType: .string)
let ok = NSPerformService("Lexis Proofread", pb)
print(ok ? "service invoked" : "service NOT found (is Lexis installed and registered? try `/System/Library/CoreServices/pbs -update`)")
exit(ok ? 0 : 1)

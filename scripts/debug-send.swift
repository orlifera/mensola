// Sends one command to a Debug build that runs with MENSOLA_DATA. See Sources/App/DebugDriver.swift.
import Foundation
DistributedNotificationCenter.default().postNotificationName(Notification.Name("app.mensola.debug"), object: CommandLine.arguments.dropFirst().joined(separator: " "), userInfo: nil, deliverImmediately: true)
RunLoop.current.run(until: Date().addingTimeInterval(0.3))

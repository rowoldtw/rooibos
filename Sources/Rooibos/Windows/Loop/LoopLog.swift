//
//  LoopLog.swift
//  Rooibos
//
//  Stands in for Scribe, the logging library Loop uses, so its window engine logs to Rooibos's log.
//

import OSLog

struct LoopLog: Sendable {
    private let logger: Logger

    init(_ category: String) {
        logger = Logger(subsystem: "com.rowoldtw.rooibos", category: "Windows.\(category)")
    }

    /// Kept in the system log (info isn't, unless it's being watched).
    func notice(_ message: @autoclosure () -> String) { let text = message(); logger.notice("\(text, privacy: .public)") }
    func info(_ message: @autoclosure () -> String) { let text = message(); logger.info("\(text, privacy: .public)") }
    func debug(_ message: @autoclosure () -> String) { let text = message(); logger.debug("\(text, privacy: .public)") }
    func success(_ message: @autoclosure () -> String) { let text = message(); logger.info("\(text, privacy: .public)") }
    func warn(_ message: @autoclosure () -> String) { let text = message(); logger.warning("\(text, privacy: .public)") }
    func error(_ message: @autoclosure () -> String) { let text = message(); logger.error("\(text, privacy: .public)") }
}

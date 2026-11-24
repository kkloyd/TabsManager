import Foundation

struct ProcessResult: Sendable {
    let status: Int32
    let output: String
    let error: String
}

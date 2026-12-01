import BonkCore
import Foundation

let arguments = CommandLine.arguments.dropFirst()

switch arguments.first {
case "--version", "-v":
    print("bonk \(DataFolder.version)")
default:
    FileHandle.standardError.write(Data("usage: bonk --version\n".utf8))
    exit(64)
}

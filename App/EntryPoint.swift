import SwiftUI

@main
enum EntryPoint {
    static func main() {
        if let command = CommandLineTool.command(from: CommandLine.arguments) {
            exit(CommandLineTool.run(command))
        }
        RightHandApp.main()
    }
}

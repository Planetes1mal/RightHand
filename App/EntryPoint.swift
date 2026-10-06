import SwiftUI

/// 程序入口：带已知的命令行参数时按命令行工具运行（见 `CommandLineTool`），否则打开设置界面。
@main
enum EntryPoint {
    static func main() {
        if let command = CommandLineTool.command(from: CommandLine.arguments) {
            exit(CommandLineTool.run(command))
        }
        RightHandApp.main()
    }
}

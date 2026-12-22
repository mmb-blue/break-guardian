// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BreakGuardian",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "BreakGuardian", targets: ["BreakGuardian"])
    ],
    targets: [
        .executableTarget(
            name: "BreakGuardian",
            path: ".",
            exclude: [
                "README.md",
                "CHANGELOG.md",
                "CONTRIBUTING.md",
                "LICENSE",
                "config.example.json",
                ".gitignore",
                ".github",
                "docs",
                "scripts",
                "tests"
            ],
            sources: ["macos"],
            resources: [
                .copy("ui")
            ]
        )
    ]
)

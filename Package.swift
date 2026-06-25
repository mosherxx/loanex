// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "Loanex",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "LoanCalculatorCore",
            targets: ["LoanCalculatorCore"]
        ),
        .executable(
            name: "LoanexApp",
            targets: ["LoanexApp"]
        ),
        .executable(
            name: "LoanCalculatorValidation",
            targets: ["LoanCalculatorValidation"]
        )
    ],
    targets: [
        .target(
            name: "LoanCalculatorCore"
        ),
        .executableTarget(
            name: "LoanexApp",
            dependencies: ["LoanCalculatorCore"],
            path: "Sources/LoanexApp"
        ),
        .executableTarget(
            name: "LoanCalculatorValidation",
            dependencies: ["LoanCalculatorCore"]
        ),
        .testTarget(
            name: "LoanCalculatorCoreTests",
            dependencies: ["LoanCalculatorCore"]
        )
    ]
)

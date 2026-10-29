// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Lune",
    platforms: [
        .iOS(.v18)
    ],
    products: [
        .library(
            name: "Lune",
            targets: ["Lune"]
        )
    ],
    targets: [
        .target(
            name: "Lune",
            path: "Lune",
            exclude: [
                "Resources/Info.plist"
            ],
            resources: [
                .process("Resources/Assets.xcassets"),
                .process("Resources/Fonts"),
                .process("Resources/ar.lproj"),
                .process("Resources/de.lproj"),
                .process("Resources/en.lproj"),
                .process("Resources/it.lproj"),
                .process("Resources/ja.lproj"),
                .process("Resources/ko.lproj"),
                .process("Resources/tr.lproj"),
                .process("Resources/es.lproj"),
                .process("Resources/fa.lproj"),
                .process("Resources/fr.lproj"),
                .process("Resources/pl.lproj"),
                .process("Resources/pt-BR.lproj"),
                .process("Resources/pt.lproj"),
                .process("Resources/ru.lproj"),
                .process("Resources/zh-Hans.lproj")
            ]
        )
    ]
)

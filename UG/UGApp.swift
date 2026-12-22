//
//  UGApp.swift
//  UG
//

import SwiftUI

@main
struct UGApp: App {
    init() { AdBlockEngine.shared.prepare {} }
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

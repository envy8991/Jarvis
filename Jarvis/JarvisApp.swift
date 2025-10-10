//
//  JarvisApp.swift
//  Jarvis
//
//  Created by Quinton Thompson on 10/6/25.
//

import SwiftUI

@main
struct JarvisApp: App {
    @StateObject private var vm = JarvisViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(vm)
        }
    }
}

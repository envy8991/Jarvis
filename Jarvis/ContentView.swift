//
//  ContentView.swift
//  Jarvis
//
//  Created by Quinton Thompson on 10/6/25.
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var vm: JarvisViewModel

    var body: some View {
        ZStack {
            JarvisHUD()
                .environmentObject(vm)
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .background(Color.black)
    }
}

#Preview {
    ContentView()
        .environmentObject(JarvisViewModel())
}

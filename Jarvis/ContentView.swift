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
        .alert("System Notice", isPresented: $vm.showAlert) {
            if vm.alertMessage == missingAPIKeyMessage {
                Button("Open Settings") {
                    vm.showAlert = false
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
                        vm.showSettings = true
                    }
                }
            }
            Button("Dismiss", role: .cancel) {
                vm.showAlert = false
            }
        } message: {
            Text(vm.alertMessage)
        }
    }

    private var missingAPIKeyMessage: String {
        JarvisError.missingAPIKey.errorDescription ?? ""
    }
}

#Preview {
    ContentView()
        .environmentObject(JarvisViewModel())
}

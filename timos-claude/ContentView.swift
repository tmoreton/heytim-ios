import SwiftUI

struct ContentView: View {
    @StateObject private var vm = ChatViewModel()
    @State private var showSidebar = false

    var body: some View {
        ZStack(alignment: .leading) {
            ChatView(onMenu: { withAnimation(.spring(duration: 0.3)) { showSidebar = true } })
                .environmentObject(vm)
                .disabled(showSidebar)

            if showSidebar {
                Color.black.opacity(0.25)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .onTapGesture {
                        withAnimation(.spring(duration: 0.3)) { showSidebar = false }
                    }
            }

            SidebarView(onSelect: {
                withAnimation(.spring(duration: 0.3)) { showSidebar = false }
            })
            .environmentObject(vm)
            .frame(width: UIScreen.main.bounds.width * 0.82)
            .background(Theme.background)
            .offset(x: showSidebar ? 0 : -UIScreen.main.bounds.width)
            .shadow(color: .black.opacity(showSidebar ? 0.2 : 0), radius: 16)
        }
        .task {
            await vm.bootstrap()
        }
        .onChange(of: showSidebar) { _, isOpen in
            if isOpen {
                Task {
                    await vm.refreshHealth()
                    await vm.refreshSessions()
                }
            }
        }
    }
}

#Preview {
    ContentView()
}

import SwiftUI

struct ContentView: View {
    @StateObject private var vm = ChatViewModel()
    @State private var showSidebar = false

    var body: some View {
        GeometryReader { geo in
            let screenWidth = geo.size.width
            let sidebarWidth = screenWidth * 0.82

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
                .frame(width: sidebarWidth)
                .background(Theme.background)
                .offset(x: showSidebar ? 0 : -screenWidth)
                .shadow(color: .black.opacity(showSidebar ? 0.2 : 0), radius: 16)
            }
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

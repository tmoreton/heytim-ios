import SwiftUI
import UIKit

enum Theme {
    static let tealDark = Color(red: 13/255, green: 148/255, blue: 136/255)
    static let tealLight = Color(red: 94/255, green: 234/255, blue: 212/255)
    static let tealGradient = LinearGradient(
        colors: [tealDark, tealLight],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let background = Color(red: 248/255, green: 247/255, blue: 244/255)
    static let surface = Color.white
    static let bubbleUser = Color(red: 232/255, green: 230/255, blue: 225/255)
    static let textPrimary = Color(red: 28/255, green: 28/255, blue: 28/255)
    static let textSecondary = Color(red: 140/255, green: 140/255, blue: 140/255)
    static let inputBackground = Color(red: 242/255, green: 240/255, blue: 235/255)

    static let serifLarge = Font.system(size: 30, weight: .regular, design: .serif)
}

extension View {
    /// Dismisses the keyboard when the user taps the receiver. Attached as a
    /// simultaneous gesture so buttons and other controls inside still work.
    func dismissKeyboardOnTap() -> some View {
        simultaneousGesture(
            TapGesture().onEnded {
                UIApplication.shared.sendAction(
                    #selector(UIResponder.resignFirstResponder),
                    to: nil, from: nil, for: nil
                )
            }
        )
    }
}

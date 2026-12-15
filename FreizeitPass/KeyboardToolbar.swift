//
//  KeyboardToolbar.swift
//  FreizeitPass
//
//  Einheitlicher „Fertig"-Button über der Tastatur auf allen Seiten mit
//  Texteingabe. Blendet die Tastatur aus, egal welches Feld gerade aktiv ist
//  (globales resignFirstResponder).
//

import SwiftUI

extension View {
    /// Fügt einen „Fertig"-Button rechts über der Tastatur hinzu.
    func keyboardDoneButton() -> some View {
        modifier(KeyboardDoneButton())
    }
}

private struct KeyboardDoneButton: ViewModifier {
    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button {
                    UIApplication.shared.dismissKeyboard()
                } label: {
                    Text("done").fontWeight(.semibold)
                }
            }
        }
    }
}

extension UIApplication {
    func dismissKeyboard() {
        sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

import SwiftUI

/// Ask's eraser: once a conversation has started, one tap clears it and brings back the
/// opening screen (Android: the eraser beside Deep Reading). Its own view keeps AskView's body
/// small enough to type-check.
struct AskEraserButton: View {
    let model: AskModel

    var body: some View {
        if !model.messages.isEmpty {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { model.clearConversation() }
            } label: {
                Image(systemName: "eraser")
            }
            .accessibilityLabel("Clear chat")
            .disabled(!model.canStartQuestion)
            .sensoryFeedback(.impact(weight: .medium), trigger: model.messages.isEmpty)
        }
    }
}

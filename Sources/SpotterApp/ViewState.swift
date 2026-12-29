import SwiftUI

/// A view's own small state, like `@State`. SwiftUI's `@State` is a macro whose plugin ships only with Xcode, and
/// Spotter builds with the Command Line Tools alone; this wraps the same storage. `$name` gives a binding.
@propertyWrapper struct ViewState<Value>: DynamicProperty {
    private let state: State<Value>
    init(wrappedValue: Value) { state = State(initialValue: wrappedValue) }
    var wrappedValue: Value {
        get { state.wrappedValue }
        nonmutating set { state.wrappedValue = newValue }
    }
    var projectedValue: Binding<Value> { state.projectedValue }
}

//
//  FreizeitWidgetBundle.swift
//  FreizeitWidgetExtension
//
//  Einstiegspunkt des Widget-Targets. Registriert beide Widgets.
//  @main darf NUR hier stehen (nicht in FreizeitWidget.swift).
//

import WidgetKit
import SwiftUI

@main
struct FreizeitWidgetBundle: WidgetBundle {
    var body: some Widget {
        FreizeitWidget()        // small + medium
        FreizeitLargeWidget()   // large
    }
}

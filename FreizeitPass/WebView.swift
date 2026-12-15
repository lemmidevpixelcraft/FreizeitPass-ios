//
//  WebView.swift
//  FreizeitPass
//
//  Created by Simon Außerlechner on 20.06.26.
//


//
//  WebView.swift
//  FreizeitPass
//
//  Einfache In-App-Webansicht (z.B. für Schwimmbad-Auslastungsseiten).
//

import SwiftUI
import WebKit

struct WebView: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> WKWebView {
        let v = WKWebView()
        v.load(URLRequest(url: url))
        return v
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct OccupancyView: View {
    let title: String
    let url: URL
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            WebView(url: url)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("occupancy_title")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("done") { dismiss() } }
                    ToolbarItem(placement: .topBarTrailing) {
                        Link(destination: url) { Image(systemName: "safari") }
                    }
                }
        }
    }
}
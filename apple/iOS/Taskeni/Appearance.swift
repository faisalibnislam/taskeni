import SwiftUI
import UIKit

/// Geist in the UIKit parts SwiftUI doesn't style: navigation titles, the tab bar, segmented
/// controls, search fields and bar buttons, at the system's sizes (they scale with Dynamic Type).
@MainActor
enum Appearance {
    static func apply() {
        let title: [NSAttributedString.Key: Any] = [.font: Geist.ui(17, .medium, relativeTo: .headline)]
        let large: [NSAttributedString.Key: Any] = [.font: Geist.ui(34, .light, relativeTo: .largeTitle), .kern: -0.6]
        let nav = UINavigationBar.appearance()
        nav.titleTextAttributes = title
        nav.largeTitleTextAttributes = large

        let item = UITabBarItem.appearance()
        item.setTitleTextAttributes([.font: Geist.ui(10, .medium, relativeTo: .caption2)], for: .normal)

        let seg = UISegmentedControl.appearance()
        seg.setTitleTextAttributes([.font: Geist.ui(13, .regular, relativeTo: .footnote)], for: .normal)
        seg.setTitleTextAttributes([.font: Geist.ui(13, .medium, relativeTo: .footnote)], for: .selected)

        UITextField.appearance(whenContainedInInstancesOf: [UISearchBar.self]).font = Geist.ui(17, relativeTo: .body)
        UIBarButtonItem.appearance().setTitleTextAttributes([.font: Geist.ui(17, .regular, relativeTo: .body)], for: .normal)
    }
}

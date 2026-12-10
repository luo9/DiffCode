import SwiftUI

/// Slim UI: clearer edges between the parts of a column (the Log's search, its commits, and the commit's details).
extension SlimUI {
    /// The line between two parts: the theme's border, darker than the hairlines within a part.
    static var sectionColor: Color { .difBorder }

    /// A part set apart from the list above it, such as a commit's details: the window's shade, not the panel's.
    static var detailBackground: Color { .difWindow }

    /// A hairline across the column, with room above it when it closes a bar of controls (`under`).
    static func sectionLine(under: Bool = false) -> some View {
        Rectangle().fill(Color.difHairline).frame(height: 1).padding(.top, under ? 6 : 0)
    }
}
